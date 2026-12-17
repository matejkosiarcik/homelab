use crate::{
    process,
    wait::{self, Cancellation},
};
use anyhow::{Context, Result, bail};
use std::{
    process::{Command, Stdio},
    thread,
    time::Duration,
};

pub fn check(cancellation: &Cancellation, endpoints: &[&str]) -> Result<()> {
    check_with_env(cancellation, endpoints, &[])
}

fn check_with_env(
    cancellation: &Cancellation,
    endpoints: &[&str],
    environment: &[(&str, &str)],
) -> Result<()> {
    if cancellation.is_cancelled() {
        bail!("healthcheck cancelled");
    }
    let mut command = Command::new("healthcheck");
    process::set_env(&mut command, environment.iter().copied());
    for endpoint in endpoints {
        command.arg("--endpoint").arg(endpoint);
    }
    command.stdin(Stdio::null());
    command.stdout(Stdio::null()).stderr(Stdio::null());
    let mut child = process::spawn_command(&mut command)?;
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
    until_with_env(timeout, endpoints, &[])
}

pub fn until_with_env(
    timeout: Duration,
    endpoints: &[&str],
    environment: &[(&str, &str)],
) -> Result<()> {
    let cancellation = Cancellation::with_timeout(timeout);
    wait::until(&cancellation, Duration::from_secs(1), |cancellation| {
        check_with_env(cancellation, endpoints, environment)
    })
    .with_context(|| format!("healthcheck did not succeed within {timeout:?}"))
}
