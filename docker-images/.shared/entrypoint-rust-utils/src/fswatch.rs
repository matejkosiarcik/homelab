use anyhow::{Context, Result, bail};
use inotify::{Inotify, WatchDescriptor, WatchMask};
use nix::poll::{PollFd, PollFlags, PollTimeout, poll};
use std::{
    collections::HashMap,
    fs,
    io::{self, Write},
    os::{fd::AsFd, unix::net::UnixStream},
    path::{Path, PathBuf},
    sync::{
        Mutex,
        atomic::{AtomicBool, Ordering},
    },
};

pub type Events = u32;
pub const ATTRIBUTES: Events = libc::IN_ATTRIB;
pub const CLOSE_WRITE: Events = libc::IN_CLOSE_WRITE;
pub const CREATE: Events = libc::IN_CREATE;
pub const DELETE: Events = libc::IN_DELETE;
pub const MODIFY: Events = libc::IN_MODIFY;
pub const MOVE: Events = libc::IN_MOVED_FROM | libc::IN_MOVED_TO;

pub struct Watcher {
    inotify: Mutex<Inotify>,
    wake_read: UnixStream,
    wake_write: UnixStream,
    closed: AtomicBool,
    root: PathBuf,
    events: Events,
    recursive: bool,
    directories: Mutex<HashMap<WatchDescriptor, PathBuf>>,
    watching: AtomicBool,
}

impl Watcher {
    pub fn new(root: impl AsRef<Path>, events: Events, recursive: bool) -> Result<Self> {
        let inotify = Inotify::init().context("initialize file watcher")?;
        let (wake_read, wake_write) =
            UnixStream::pair().context("initialize file watcher wake pipe")?;
        let watcher = Self {
            inotify: Mutex::new(inotify),
            wake_read,
            wake_write,
            closed: AtomicBool::new(false),
            root: root.as_ref().to_path_buf(),
            events,
            recursive,
            directories: Mutex::new(HashMap::new()),
            watching: AtomicBool::new(false),
        };
        watcher.add_tree(&watcher.root)?;
        if watcher.directories.lock().unwrap().is_empty() {
            bail!("watch directory does not exist: {}", watcher.root.display());
        }
        Ok(watcher)
    }

    pub fn close(&self) -> Result<()> {
        if !self.closed.swap(true, Ordering::SeqCst) {
            (&self.wake_write)
                .write_all(&[1])
                .context("stop file watcher")?;
        }
        Ok(())
    }

    fn add_tree(&self, root: &Path) -> Result<()> {
        let info = match fs::symlink_metadata(root) {
            Ok(info) => info,
            Err(err) if err.kind() == io::ErrorKind::NotFound => return Ok(()),
            Err(err) => {
                return Err(err)
                    .with_context(|| format!("inspect watch directory {}", root.display()));
            }
        };
        if !info.is_dir() {
            return Ok(());
        }
        let mut mask = self.events
            | libc::IN_DELETE_SELF
            | libc::IN_MOVE_SELF
            | libc::IN_ONLYDIR
            | libc::IN_DONT_FOLLOW;
        if self.recursive {
            mask |= libc::IN_CREATE | libc::IN_DELETE | libc::IN_MOVED_FROM | libc::IN_MOVED_TO;
        }
        let descriptor = match self
            .inotify
            .lock()
            .unwrap()
            .watches()
            .add(root, WatchMask::from_bits_retain(mask))
        {
            Ok(descriptor) => descriptor,
            Err(err) if err.kind() == io::ErrorKind::NotFound => return Ok(()),
            Err(err) => {
                return Err(err).with_context(|| format!("watch directory {}", root.display()));
            }
        };
        self.directories
            .lock()
            .unwrap()
            .insert(descriptor, root.to_path_buf());
        if self.recursive {
            for entry in fs::read_dir(root)
                .with_context(|| format!("inspect watch directory {}", root.display()))?
            {
                self.add_tree(&entry?.path())?;
            }
        }
        Ok(())
    }

    fn remove_tree(&self, root: &Path) -> Result<()> {
        let mut directories = self.directories.lock().unwrap();
        for (descriptor, path) in directories.clone() {
            if !path.starts_with(root) {
                continue;
            }
            if let Err(err) = self
                .inotify
                .lock()
                .unwrap()
                .watches()
                .remove(descriptor.clone())
            {
                if err.raw_os_error() != Some(libc::EINVAL) {
                    return Err(err)
                        .with_context(|| format!("stop watching directory {}", path.display()));
                }
            }
            directories.remove(&descriptor);
        }
        Ok(())
    }

    pub fn watch<F>(&self, mut handle: F) -> Result<()>
    where
        F: FnMut(&Path, Events) -> Result<()>,
    {
        if self.watching.swap(true, Ordering::SeqCst) {
            bail!("file watcher is already running");
        }
        struct Watching<'a>(&'a AtomicBool);
        impl Drop for Watching<'_> {
            fn drop(&mut self) {
                self.0.store(false, Ordering::SeqCst);
            }
        }
        let _watching = Watching(&self.watching);
        let mut buffer = vec![0_u8; 64 * 1024];
        loop {
            if self.closed.load(Ordering::SeqCst) {
                bail!("file watcher closed");
            }
            let records = {
                let mut inotify = self.inotify.lock().unwrap();
                let mut fds = [
                    PollFd::new(inotify.as_fd(), PollFlags::POLLIN),
                    PollFd::new(self.wake_read.as_fd(), PollFlags::POLLIN),
                ];
                match poll(&mut fds, PollTimeout::NONE) {
                    Ok(_) => {}
                    Err(nix::errno::Errno::EINTR) => continue,
                    Err(err) => return Err(err.into()),
                }
                if self.closed.load(Ordering::SeqCst) {
                    bail!("file watcher closed");
                }
                match inotify.read_events(&mut buffer) {
                    Ok(events) => events
                        .map(|event| {
                            (
                                event.wd,
                                event.mask.bits(),
                                event.name.map(|name| name.to_os_string()),
                            )
                        })
                        .collect::<Vec<_>>(),
                    Err(err)
                        if matches!(
                            err.kind(),
                            io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
                        ) =>
                    {
                        continue;
                    }
                    Err(err) => return Err(err.into()),
                }
            };
            for (descriptor, mask, name) in records {
                if mask & libc::IN_Q_OVERFLOW != 0 {
                    bail!("file watch event queue overflow");
                }
                let directory = self.directories.lock().unwrap().get(&descriptor).cloned();
                let Some(directory) = directory else { continue };
                if mask & libc::IN_IGNORED != 0 {
                    self.directories.lock().unwrap().remove(&descriptor);
                    if directory == self.root {
                        bail!("root watch directory was removed: {}", self.root.display());
                    }
                    continue;
                }
                if directory == self.root && mask & (libc::IN_DELETE_SELF | libc::IN_MOVE_SELF) != 0
                {
                    bail!(
                        "root watch directory was removed or moved: {}",
                        self.root.display()
                    );
                }
                let path = name.map_or(directory.clone(), |name| directory.join(name));
                if self.recursive && mask & libc::IN_ISDIR != 0 {
                    if mask & (libc::IN_CREATE | libc::IN_MOVED_TO) != 0 {
                        self.add_tree(&path)?;
                    }
                    if mask & (libc::IN_DELETE | libc::IN_MOVED_FROM) != 0 {
                        self.remove_tree(&path)?;
                    }
                }
                let events = mask & self.events;
                if events != 0 {
                    handle(&path, events)?;
                }
            }
        }
    }
}
