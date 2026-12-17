use crate::wait::{self, Cancellation};
use anyhow::{bail, Result};
use std::{
    process::{Command, Stdio},
    thread,
    time::Duration,
};

pub fn check(cancellation: &Cancellation, quiet: bool, endpoints: &[&str]) -> Result<()> {
    if cancellation.is_cancelled() {
        bail!("healthcheck cancelled");
    }
    let mut command = Command::new("healthcheck");
    for endpoint in endpoints {
        command.arg("--endpoint").arg(endpoint);
    }
    command.stdin(Stdio::null());
    if quiet {
        command.stdout(Stdio::null()).stderr(Stdio::null());
    }
    let mut child = command.spawn()?;
    loop {
        if cancellation.is_cancelled() {
            let _ = child.kill();
            let _ = child.wait();
            bail!("healthcheck cancelled");
        }
        if let Some(status) = child.try_wait()? {
            if !status.success() {
                bail!("healthcheck exited with {status}");
            }
            return Ok(());
        }
        thread::sleep(Duration::from_millis(20));
    }
}

pub fn until(
    cancellation: &Cancellation,
    interval: Duration,
    quiet: bool,
    endpoints: &[&str],
) -> Result<()> {
    wait::until(cancellation, interval, |cancellation| {
        check(cancellation, quiet, endpoints)
    })
}
