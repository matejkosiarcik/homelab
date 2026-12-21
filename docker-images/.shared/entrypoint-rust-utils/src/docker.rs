use crate::{process, wait::Cancellation};
use anyhow::{Context, Result, bail, ensure};
use std::{
    io::Read,
    process::{Command, Stdio},
    thread,
    time::Duration,
};

/// Checks that a container with exactly this name is running, like a non-empty
/// `docker ps --quiet --filter name=^<name>$ --filter status=running`; kills `docker` when cancelled
pub fn check_container_running(name: &str, cancellation: &Cancellation) -> Result<()> {
    let mut child = process::spawn_command(
        Command::new("docker")
            .args(["ps", "--quiet", "--filter"])
            .arg(format!("name=^{name}$"))
            .args(["--filter", "status=running"])
            .stdin(Stdio::null())
            .stdout(Stdio::piped()),
    )?;
    let mut stdout = child.stdout.take().expect("docker ps stdout was piped");
    // Drain stdout while polling the child so a full pipe cannot block the command
    let output = thread::spawn(move || {
        let mut bytes = Vec::new();
        stdout.read_to_end(&mut bytes)?;
        Ok::<_, std::io::Error>(bytes.into_iter().any(|byte| byte != b'\n'))
    });
    let result = (|| -> Result<()> {
        let mut status = None;
        while !cancellation.is_cancelled() {
            if status.is_none() {
                status = child.try_wait().context("wait for docker ps")?;
            }
            if let Some(status) = status
                && output.is_finished()
            {
                ensure!(status.success(), "docker ps exited with {status}");
                let found = output
                    .join()
                    .ok()
                    .context("docker ps output reader panicked")?
                    .context("read docker ps output")?;
                ensure!(found, "container {name} is not running");
                return Ok(());
            }
            cancellation.wait(Duration::from_millis(20));
        }
        bail!("docker ps cancelled");
    })();
    if result.is_err() {
        let _ = child.kill();
        let _ = child.wait();
    }
    result
}
