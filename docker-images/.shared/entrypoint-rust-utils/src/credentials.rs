use anyhow::{Context, Result, bail};
use nix::unistd::{self, User};
use std::{
    ffi::CString,
    io,
    sync::mpsc,
    thread::{self, JoinHandle},
};

struct Account {
    uid: libc::uid_t,
    gid: libc::gid_t,
    groups: Vec<libc::gid_t>,
}

impl Account {
    fn homelab() -> Result<Self> {
        if unsafe { libc::geteuid() } != 0 {
            bail!("entrypoint must run as root");
        }
        let user = User::from_name("homelab")
            .context("look up homelab account")?
            .context("look up homelab account: account not found")?;
        if user.uid.is_root() {
            bail!("homelab account must not have UID 0");
        }
        let name = CString::new(user.name.as_bytes()).context("invalid homelab account name")?;
        let groups = unistd::getgrouplist(&name, user.gid)
            .context("look up homelab supplementary groups")?
            .into_iter()
            .map(|gid| gid.as_raw())
            .collect();
        Ok(Self {
            uid: user.uid.as_raw(),
            gid: user.gid.as_raw(),
            groups,
        })
    }

    fn switch_thread(&self) -> Result<()> {
        // SAFETY: Raw Linux syscalls change only this thread, and the group array remains valid during the call
        unsafe {
            if libc::syscall(libc::SYS_setgroups, self.groups.len(), self.groups.as_ptr()) == -1 {
                return Err(io::Error::last_os_error()).context("set homelab supplementary groups");
            }
            if libc::syscall(libc::SYS_setresgid, self.gid, self.gid, self.gid) == -1 {
                return Err(io::Error::last_os_error()).context("set homelab GID");
            }
            if libc::syscall(libc::SYS_setresuid, self.uid, self.uid, self.uid) == -1 {
                return Err(io::Error::last_os_error()).context("set homelab UID");
            }
        }
        Ok(())
    }
}

/// Run a callback on a dedicated thread with homelab credentials and wait for its result
pub fn run_as_homelab<F, T>(run: F) -> Result<T>
where
    F: FnOnce() -> Result<T> + Send,
    T: Send,
{
    let account = Account::homelab()?;
    thread::scope(|scope| {
        let worker = thread::Builder::new()
            .name("homelab".into())
            .spawn_scoped(scope, move || {
                account.switch_thread()?;
                run()
            })
            .context("start homelab thread")?;
        match worker.join() {
            Ok(result) => result,
            Err(panic) => std::panic::resume_unwind(panic),
        }
    })
}

/// Start a background callback on a dedicated thread with homelab credentials
pub fn spawn_as_homelab<F, T>(run: F) -> Result<JoinHandle<Result<T>>>
where
    F: FnOnce() -> Result<T> + Send + 'static,
    T: Send + 'static,
{
    let account = Account::homelab()?;
    let (ready, switched) = mpsc::sync_channel(0);
    let worker = thread::Builder::new()
        .name("homelab".into())
        .spawn(move || {
            match account.switch_thread() {
                Ok(()) => {
                    if ready.send(Ok(())).is_err() {
                        bail!("homelab caller stopped waiting");
                    }
                }
                Err(err) => {
                    let _ = ready.send(Err(err));
                    bail!("homelab credential setup failed");
                }
            }
            run()
        })
        .context("start homelab thread")?;
    match switched
        .recv()
        .context("homelab thread exited before credential setup")?
    {
        Ok(()) => Ok(worker),
        Err(err) => {
            let _ = worker.join();
            Err(err)
        }
    }
}
