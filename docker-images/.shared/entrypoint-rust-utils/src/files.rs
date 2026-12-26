use anyhow::{Context, Result, bail};
use std::{
    ffi::CString,
    fs::{self, FileTimes, OpenOptions},
    io::{self, Write},
    os::fd::IntoRawFd,
    os::unix::{
        ffi::OsStrExt,
        fs::{DirBuilderExt, MetadataExt, OpenOptionsExt, PermissionsExt, symlink},
    },
    path::Path,
    time::SystemTime,
};

/// A temporary directory removed when dropped or explicitly closed
#[derive(Debug)]
pub struct TemporaryDirectory(tempfile::TempDir);

impl TemporaryDirectory {
    pub fn path(&self) -> &Path {
        self.0.path()
    }

    pub fn close(self) -> Result<()> {
        let path = self.0.path().to_path_buf();
        self.0
            .close()
            .with_context(|| format!("remove temporary directory {}", path.display()))
    }
}

/// Create a temporary directory in the operating system's default temporary directory
pub fn temporary_directory(prefix: &str) -> Result<TemporaryDirectory> {
    temporary_directory_in(std::env::temp_dir(), prefix)
}

/// Create a temporary directory inside the given directory
pub fn temporary_directory_in(directory: impl AsRef<Path>, prefix: &str) -> Result<TemporaryDirectory> {
    let directory = directory.as_ref();
    tempfile::Builder::new()
        .prefix(prefix)
        .tempdir_in(directory)
        .map(TemporaryDirectory)
        .with_context(|| format!("create temporary directory in {}", directory.display()))
}

/// Create or update each file's timestamps without changing its contents
pub fn touch_files<I, P>(paths: I) -> Result<()>
where
    I: IntoIterator<Item = P>,
    P: AsRef<Path>,
{
    touch_files_impl(paths, None)
}

/// Touch each file and set its exact mode, including for existing files
pub fn touch_files_with_mode<I, P>(paths: I, mode: u32) -> Result<()>
where
    I: IntoIterator<Item = P>,
    P: AsRef<Path>,
{
    touch_files_impl(paths, Some(mode))
}

fn touch_files_impl<I, P>(paths: I, mode: Option<u32>) -> Result<()>
where
    I: IntoIterator<Item = P>,
    P: AsRef<Path>,
{
    for path in paths {
        let path = path.as_ref();
        let now = SystemTime::now();
        let times = FileTimes::new().set_accessed(now).set_modified(now);
        if mode.is_none() {
            match set_current_times(path) {
                Ok(()) => continue,
                Err(err) if err.kind() == io::ErrorKind::NotFound => {}
                Err(err) => return Err(err).with_context(|| format!("update timestamps for {}", path.display())),
            }
        }

        let file = OpenOptions::new()
            .create(true)
            .write(true)
            .truncate(false)
            .mode(mode.unwrap_or(0o666))
            .open(path)
            .with_context(|| format!("open file for touch {}", path.display()))?;
        file.set_times(times)
            .with_context(|| format!("update timestamps for {}", path.display()))?;
        if let Some(mode) = mode {
            file.set_permissions(fs::Permissions::from_mode(mode))
                .with_context(|| format!("set permissions on {}", path.display()))?;
        }
    }
    Ok(())
}

fn set_current_times(path: &Path) -> io::Result<()> {
    let path =
        CString::new(path.as_os_str().as_bytes()).map_err(|err| io::Error::new(io::ErrorKind::InvalidInput, err))?;
    if unsafe { libc::utimensat(libc::AT_FDCWD, path.as_ptr(), std::ptr::null(), 0) } < 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(())
}

pub fn write_file_with_mode(path: impl AsRef<Path>, data: &[u8], mode: u32) -> Result<()> {
    let mut file = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .mode(mode)
        .open(path)?;
    file.set_permissions(fs::Permissions::from_mode(mode))?;
    let result = file.write_all(data);
    let close_result = close(file);
    result?;
    close_result?;
    Ok(())
}

/// Replace an existing regular file atomically, retaining its permissions
pub fn replace_file_atomic(path: impl AsRef<Path>, data: &[u8]) -> Result<()> {
    let path = path.as_ref();
    let metadata = fs::symlink_metadata(path).with_context(|| format!("inspect file {}", path.display()))?;
    if !metadata.is_file() {
        bail!("not a regular file: {}", path.display());
    }
    let directory = path
        .parent()
        .filter(|parent| !parent.as_os_str().is_empty())
        .unwrap_or(Path::new("."));
    let mut temporary = tempfile::Builder::new()
        .prefix(".homelab-")
        .tempfile_in(directory)
        .with_context(|| format!("create temporary file in {}", directory.display()))?;
    temporary
        .write_all(data)
        .with_context(|| format!("write temporary file for {}", path.display()))?;
    temporary
        .as_file()
        .set_permissions(metadata.permissions())
        .with_context(|| format!("set permissions for {}", path.display()))?;
    temporary
        .persist(path)
        .with_context(|| format!("replace file {}", path.display()))?;
    Ok(())
}

/// Set the exact mode of an existing path
pub fn set_mode(path: impl AsRef<Path>, mode: u32) -> Result<()> {
    let path = path.as_ref();
    fs::set_permissions(path, fs::Permissions::from_mode(mode))
        .with_context(|| format!("set permissions on {}", path.display()))
}

/// Create a single directory and set its exact mode, regardless of the umask
pub fn create_directory_with_mode(path: impl AsRef<Path>, mode: u32) -> Result<()> {
    let path = path.as_ref();
    fs::DirBuilder::new()
        .mode(mode)
        .create(path)
        .with_context(|| format!("create directory {}", path.display()))?;
    set_mode(path, mode)
}

pub fn symlink_file(source: impl AsRef<Path>, destination: impl AsRef<Path>) -> Result<()> {
    let source = source.as_ref();
    let destination = destination.as_ref();
    let destination = if destination.is_dir() {
        destination.join(source.file_name().unwrap_or(source.as_os_str()))
    } else {
        destination.to_path_buf()
    };
    match fs::symlink_metadata(&destination) {
        Ok(info) if info.is_dir() => bail!("cannot replace directory {} with a symlink", destination.display()),
        Ok(_) => fs::remove_file(&destination)?,
        Err(err) if err.kind() == io::ErrorKind::NotFound => {}
        Err(err) => return Err(err.into()),
    }
    symlink(source, destination)?;
    Ok(())
}

pub fn copy_file(source: impl AsRef<Path>, destination: impl AsRef<Path>) -> Result<()> {
    let source = source.as_ref();
    let info = fs::metadata(source)?;
    if !info.is_file() {
        bail!("source is not a regular file: {}", source.display());
    }
    copy_regular(source, destination.as_ref(), &info)
}

pub fn copy_directory_contents(source: impl AsRef<Path>, destination: impl AsRef<Path>) -> Result<()> {
    let source = source.as_ref();
    let destination = destination.as_ref();
    let info = fs::metadata(source).with_context(|| format!("inspect source directory {}", source.display()))?;
    if !info.is_dir() {
        bail!("source is not a directory: {}", source.display());
    }
    fs::create_dir_all(destination).with_context(|| format!("create directory {}", destination.display()))?;
    if fs::canonicalize(destination)?.starts_with(fs::canonicalize(source)?) {
        bail!("destination is inside source directory: {}", destination.display());
    }
    copy_contents(source, destination)
}

fn copy_contents(source: &Path, destination: &Path) -> Result<()> {
    let mut entries = fs::read_dir(source)
        .with_context(|| format!("read directory {}", source.display()))?
        .collect::<io::Result<Vec<_>>>()?;
    entries.sort_by_key(|entry| entry.file_name());
    for entry in entries {
        let from = entry.path();
        let to = destination.join(entry.file_name());
        let info = fs::symlink_metadata(&from)?;
        if info.is_dir() {
            let created = match fs::DirBuilder::new().mode(info.mode() | 0o700).create(&to) {
                Ok(()) => true,
                Err(err) if err.kind() == io::ErrorKind::AlreadyExists => false,
                Err(err) => {
                    return Err(err).with_context(|| format!("create directory {}", to.display()));
                }
            };
            let dest_info = fs::metadata(&to)
                .ok()
                .filter(|info| info.is_dir())
                .with_context(|| format!("destination is not a directory: {}", to.display()))?;
            copy_contents(&from, &to)?;
            if created {
                fs::set_permissions(&to, fs::Permissions::from_mode(info.mode() & dest_info.mode() & 0o777))?;
            }
        } else if info.is_file() {
            copy_regular(&from, &to, &info)?;
        } else if info.file_type().is_symlink() {
            let target = fs::read_link(&from)?;
            match fs::symlink_metadata(&to) {
                Ok(existing) if existing.is_dir() => {
                    bail!("cannot overwrite directory {} with a symlink", to.display())
                }
                Ok(_) => fs::remove_file(&to)?,
                Err(err) if err.kind() == io::ErrorKind::NotFound => {}
                Err(err) => return Err(err.into()),
            }
            symlink(target, to)?;
        } else {
            bail!("unsupported file type: {}", from.display());
        }
    }
    Ok(())
}

fn copy_regular(source: &Path, destination: &Path, info: &fs::Metadata) -> Result<()> {
    if let Ok(dest) = fs::metadata(destination) {
        if info.dev() == dest.dev() && info.ino() == dest.ino() {
            bail!("source and destination are the same file: {}", source.display());
        }
    }
    let mut input = fs::File::open(source)?;
    let mut output = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .mode(info.mode() & 0o777)
        .open(destination)?;
    let result = io::copy(&mut input, &mut output);
    let close_result = close(output);
    result?;
    close_result?;
    Ok(())
}

pub(crate) fn close(file: fs::File) -> io::Result<()> {
    let fd = file.into_raw_fd();
    if unsafe { libc::close(fd) } < 0 {
        Err(io::Error::last_os_error())
    } else {
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::{fs::FileTypeExt, net::UnixListener};

    #[test]
    fn replace_file_atomic_preserves_mode_and_open_readers() -> Result<()> {
        use std::io::Read;

        let directory = temporary_directory("atomic-write-")?;
        let path = directory.path().join("config");
        fs::write(&path, "old")?;
        fs::set_permissions(&path, fs::Permissions::from_mode(0o640))?;
        let mut original = fs::File::open(&path)?;

        replace_file_atomic(&path, b"new")?;

        let mut old_content = String::new();
        original.read_to_string(&mut old_content)?;
        assert_eq!(old_content, "old");
        assert_eq!(fs::read(&path)?, b"new");
        assert_eq!(fs::metadata(&path)?.permissions().mode() & 0o777, 0o640);
        assert_eq!(fs::read_dir(directory.path())?.count(), 1);
        Ok(())
    }

    #[test]
    fn replace_file_atomic_rejects_symlinks() -> Result<()> {
        let directory = temporary_directory("atomic-write-")?;
        let target = directory.path().join("target");
        let link = directory.path().join("link");
        fs::write(&target, "old")?;
        symlink(&target, &link)?;

        assert!(replace_file_atomic(&link, b"new").is_err());
        assert_eq!(fs::read(&target)?, b"old");
        assert!(fs::symlink_metadata(link)?.file_type().is_symlink());
        Ok(())
    }

    #[test]
    fn touch_updates_an_existing_socket_without_replacing_it() -> Result<()> {
        let directory = temporary_directory("touch-")?;
        let path = directory.path().join("socket");
        let _listener = UnixListener::bind(&path)?;
        let old = SystemTime::UNIX_EPOCH;
        let c_path = CString::new(path.as_os_str().as_bytes())?;
        let times = [libc::timespec { tv_sec: 0, tv_nsec: 0 }; 2];
        if unsafe { libc::utimensat(libc::AT_FDCWD, c_path.as_ptr(), times.as_ptr(), 0) } < 0 {
            return Err(io::Error::last_os_error().into());
        }
        let original = fs::metadata(&path)?;

        touch_files([&path])?;

        let updated = fs::metadata(&path)?;
        assert!(updated.file_type().is_socket());
        assert_eq!(updated.ino(), original.ino());
        assert!(updated.accessed()? > old);
        assert!(updated.modified()? > old);
        Ok(())
    }

    #[test]
    fn touch_creates_a_missing_placeholder() -> Result<()> {
        let directory = temporary_directory("touch-")?;
        let path = directory.path().join("socket");

        touch_files([&path])?;

        let metadata = fs::metadata(path)?;
        assert!(metadata.is_file());
        assert_eq!(metadata.len(), 0);
        Ok(())
    }
}
