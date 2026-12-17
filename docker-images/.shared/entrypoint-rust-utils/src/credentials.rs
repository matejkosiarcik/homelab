use anyhow::{Context, Result, bail};
use nix::unistd::{self, Gid, Uid, User};
use std::{
    env,
    ffi::{CString, OsString},
};

struct Restore {
    uid: Uid,
    gid: Gid,
    groups: Vec<Gid>,
    environment: Vec<(&'static str, Option<OsString>)>,
    active: bool,
}

impl Restore {
    fn restore(&mut self) -> Result<()> {
        if !self.active {
            return Ok(());
        }
        self.active = false;
        for (name, value) in self.environment.drain(..).rev() {
            // SAFETY: The guard is private to run_as_homelab, whose caller must guarantee exclusive environment access through restoration
            unsafe {
                match value {
                    Some(value) => env::set_var(name, value),
                    None => env::remove_var(name),
                }
            }
        }
        let mut errors = Vec::new();
        if let Err(err) = unistd::seteuid(self.uid) {
            errors.push(format!("restore effective UID: {err}"));
        }
        if let Err(err) = unistd::setegid(self.gid) {
            errors.push(format!("restore effective GID: {err}"));
        }
        if let Err(err) = unistd::setgroups(&self.groups) {
            errors.push(format!("restore supplementary groups: {err}"));
        }
        if !errors.is_empty() {
            bail!("{}", errors.join("; "));
        }
        Ok(())
    }
}
impl Drop for Restore {
    fn drop(&mut self) {
        if let Err(err) = self.restore() {
            eprintln!("failed to restore credentials during unwinding: {err:#}");
            std::process::abort();
        }
    }
}

/// # Safety
///
/// This call, including the callback and restoration, must satisfy the safety requirements of
/// `std::env::set_var` and `std::env::remove_var`. No other thread may change credentials or
/// rely on the original credentials during the call
pub unsafe fn run_as_homelab<F, T>(run: F) -> Result<T>
where
    F: FnOnce() -> Result<T>,
{
    if !Uid::effective().is_root() {
        bail!("entrypoint must run as root");
    }
    let account = User::from_name("homelab")
        .context("look up homelab account")?
        .context("look up homelab account: account not found")?;
    let name = CString::new(account.name.as_bytes())?;
    let groups =
        unistd::getgrouplist(&name, account.gid).context("look up homelab supplementary groups")?;
    let mut restore = Restore {
        uid: Uid::effective(),
        gid: Gid::effective(),
        groups: unistd::getgroups().context("get current supplementary groups")?,
        environment: Vec::new(),
        active: true,
    };
    let operation = (|| {
        unistd::setgroups(&groups).context("set homelab supplementary groups")?;
        unistd::setegid(account.gid).context("set homelab effective GID")?;
        unistd::seteuid(account.uid).context("set homelab effective UID")?;
        for (name, value) in [
            ("HOME", account.dir.into_os_string()),
            ("LOGNAME", account.name.clone().into()),
            ("MAIL", format!("/var/mail/{}", account.name).into()),
            ("SHELL", "/bin/sh".into()),
            ("USER", account.name.into()),
        ] {
            restore.environment.push((name, env::var_os(name)));
            // SAFETY: The caller guarantees exclusive environment access
            unsafe { env::set_var(name, value) };
        }
        run()
    })();
    let restored = restore.restore();
    match (operation, restored) {
        (Ok(value), Ok(())) => Ok(value),
        (Err(err), Ok(())) | (Ok(_), Err(err)) => Err(err),
        (Err(operation), Err(restored)) => bail!("{operation:#}; {restored:#}"),
    }
}
