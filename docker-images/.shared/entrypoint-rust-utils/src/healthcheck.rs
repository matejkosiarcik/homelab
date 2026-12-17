use crate::wait::{self, Cancellation};
use anyhow::{bail, Context, Result};
use std::{
    process::{Command, Stdio},
    thread,
    time::Duration,
};

pub fn check(cancellation: &Cancellation, endpoints: &[&str]) -> Result<()> {
    if cancellation.is_cancelled() {
        bail!("healthcheck cancelled");
    }
    let mut command = Command::new("healthcheck");
    for endpoint in endpoints {
        command.arg("--endpoint").arg(endpoint);
    }
    command.stdin(Stdio::null());
    command.stdout(Stdio::null()).stderr(Stdio::null());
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

pub fn until(timeout: Duration, endpoints: &[&str]) -> Result<()> {
    let cancellation = Cancellation::with_timeout(timeout);
    wait::until(&cancellation, Duration::from_secs(1), |cancellation| {
        check(cancellation, endpoints)
    })
    .with_context(|| format!("healthcheck did not succeed within {timeout:?}"))
}
