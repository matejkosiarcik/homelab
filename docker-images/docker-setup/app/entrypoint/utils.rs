use entrypoint_utils::prelude::*;
use entrypoint_utils::{process, wait::Cancellation};
use std::{
    io::Read,
    process::{Command, Stdio},
    thread,
    time::Duration,
};

pub(crate) fn check_container(target: &str, cancellation: &Cancellation) -> Result<()> {
    let mut child = process::spawn_command(
        Command::new("docker")
            .args(["ps", "--quiet", "--filter"])
            .arg(format!("name=^{target}$"))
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
                ensure!(found, "container not running");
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
