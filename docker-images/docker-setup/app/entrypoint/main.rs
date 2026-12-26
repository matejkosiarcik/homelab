use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    docker, duration, environment, logging, process, status,
    supervisor::Supervisor,
    volume,
    wait::{self, Cancellation},
};
use std::{process::Command, thread, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // printf 'starting\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    status::starting()?;

    // log INFO "Waiting for container ${HOMELAB_SETUP_TARGET_CONTAINER}"
    // timeout 90s sh -c '
    //     until [ -n "$(docker ps --quiet --filter name="^${1}\$" --filter status=running)" ]; do
    //         sleep 1
    //     done
    // ' sh "${HOMELAB_SETUP_TARGET_CONTAINER}"
    // log INFO "Container ${HOMELAB_SETUP_TARGET_CONTAINER} found"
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

    // sleep "${HOMELAB_SETUP_DELAY-10}"
    let delay = environment::get_or_default("HOMELAB_SETUP_DELAY", "10").context("Invalid setup delay")?;
    if delay != "infinity" {
        thread::sleep(duration::parse(&delay).context("Invalid setup delay")?);

        // log INFO "Starting Docker setup in container ${HOMELAB_SETUP_TARGET_CONTAINER}"
        // if [ -n "${HOMELAB_SETUP_TARGET_USER-}" ]; then
        //     docker exec --user "${HOMELAB_SETUP_TARGET_USER}" "${HOMELAB_SETUP_TARGET_CONTAINER}" sh '/homelab/setup.sh'
        // else
        //     docker exec "${HOMELAB_SETUP_TARGET_CONTAINER}" sh '/homelab/setup.sh'
        // fi
        // log INFO "Finished setup in container ${HOMELAB_SETUP_TARGET_CONTAINER}"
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

        // printf 'started\n' >'/homelab/tmpfs/status.txt'
        status::started()?;
    }

    // exec sleep infinity
    let mut supervisor = Supervisor::new()?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
