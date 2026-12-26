use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    docker, environment, logging, process, status,
    supervisor::Supervisor,
    volume,
    wait::{self, Cancellation},
};
use std::{process::Command, thread, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    let delay = environment::get_or_default("HOMELAB_SETUP_DELAY", "10")?
        .parse::<u64>()
        .context("HOMELAB_SETUP_DELAY must be a non-negative integer in seconds")?;

    status::starting()?;

    let target = environment::get("HOMELAB_SETUP_TARGET_CONTAINER")?;
    logging::info(&format!("Waiting for container {target}"));
    let deadline = Cancellation::with_timeout(Duration::from_secs(90));
    wait::exit_on_timeout(
        wait::until(&deadline, Duration::from_secs(1), |cancellation| {
            docker::check_container_running(&target, cancellation)
        }),
        &format!("Container {target} did not start"),
    );
    logging::info(&format!("Container {target} found"));

    thread::sleep(Duration::from_secs(delay));

    let mut command = Command::new("docker");
    command.arg("exec");
    let user = environment::get_or_default("HOMELAB_SETUP_TARGET_USER", "")?;
    if !user.is_empty() {
        command.arg("--user").arg(user);
    }
    command.arg(&target).args(["sh", "/homelab/setup.sh"]);
    logging::info(&format!("Starting Docker setup in container {target}"));
    process::run_command_check_exit(&mut command)?;
    logging::info(&format!("Finished setup in container {target}"));

    status::started()?;

    let mut supervisor = Supervisor::new(false)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
