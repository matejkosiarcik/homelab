use anyhow::{Context, Result, bail};
use std::{
    fs::{self, OpenOptions},
    os::unix::fs::DirBuilderExt,
    path::Path,
    sync::atomic::{AtomicU64, Ordering},
};
use walkdir::WalkDir;

static NEXT_PROBE: AtomicU64 = AtomicU64::new(0);

pub fn check_directory(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let metadata = fs::metadata(path)
        .with_context(|| format!("inspect volume directory: {}", path.display()))?;
    if !metadata.is_dir() {
        bail!("volume path is not a directory: {}", path.display());
    }
    Ok(())
}

pub fn check_writable_directory(path: impl AsRef<Path>) -> Result<()> {
    check_directory_access(path.as_ref(), true)
}

pub fn check_readonly_directory(path: impl AsRef<Path>) -> Result<()> {
    check_directory_access(path.as_ref(), false)
}

pub fn check_writable_file(path: impl AsRef<Path>) -> Result<()> {
    check_file(path.as_ref(), true)
}

pub fn check_readonly_file(path: impl AsRef<Path>) -> Result<()> {
    check_file(path.as_ref(), false)
}

pub fn check_writable_directories<P: AsRef<Path>>(paths: &[P]) -> Result<()> {
    paths.iter().try_for_each(check_writable_directory)
}

pub fn check_readonly_directories<P: AsRef<Path>>(paths: &[P]) -> Result<()> {
    paths.iter().try_for_each(check_readonly_directory)
}

pub fn check_writable_files<P: AsRef<Path>>(paths: &[P]) -> Result<()> {
    paths.iter().try_for_each(check_writable_file)
}

pub fn check_readonly_files<P: AsRef<Path>>(paths: &[P]) -> Result<()> {
    paths.iter().try_for_each(check_readonly_file)
}

/// Require at least one regular file and check that all regular files in the tree are read-only
pub fn check_readonly_files_recursive(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let mut found = false;
    for entry in WalkDir::new(path)
        .follow_root_links(false)
        .sort_by_file_name()
    {
        let entry =
            entry.with_context(|| format!("could not inspect files in {}", path.display()))?;
        if entry.file_type().is_file() {
            check_readonly_file(entry.path())
                .with_context(|| format!("could not inspect files in {}", path.display()))?;
            found = true;
        }
    }
    if !found {
        bail!("No files found in {}", path.display());
    }
    Ok(())
}

fn check_directory_access(path: &Path, writable: bool) -> Result<()> {
    check_directory(path)?;
    let probe = loop {
        let name = format!(
            ".homelab-write-check.{}.{}",
            std::process::id(),
            NEXT_PROBE.fetch_add(1, Ordering::Relaxed)
        );
        let probe = path.join(name);
        match fs::DirBuilder::new().mode(0o700).create(&probe) {
            Ok(()) => break Some(probe),
            Err(err) if err.kind() == std::io::ErrorKind::AlreadyExists => continue,
            Err(err) if writable => {
                return Err(err).with_context(|| {
                    format!("volume directory must be writable: {}", path.display())
                });
            }
            Err(_) => break None,
        }
    };
    if let Some(probe) = probe {
        fs::remove_dir(probe).context("remove volume write check")?;
        if !writable {
            bail!("volume directory must not be writable: {}", path.display());
        }
    }
    Ok(())
}

fn check_file(path: &Path, writable: bool) -> Result<()> {
    if !path.is_file() {
        bail!("volume file does not exist: {}", path.display());
    }
    match OpenOptions::new().append(true).open(path) {
        Ok(file) => {
            crate::files::close(file).context("close volume write check")?;
            if !writable {
                bail!("volume file must not be writable: {}", path.display());
            }
        }
        Err(err) if writable => {
            return Err(err)
                .with_context(|| format!("volume file must be writable: {}", path.display()));
        }
        Err(_) => {}
    }
    Ok(())
}
