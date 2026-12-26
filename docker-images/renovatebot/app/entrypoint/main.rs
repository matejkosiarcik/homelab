use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, status, supervisor::Supervisor, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/cron'
    // check_volume_directory 'rw' '/homelab/logs/default'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[
        "/homelab/logs/cron",
        "/homelab/logs/default",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // printf 'starting\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    status::starting()?;

    // RENOVATE_CONFIG_FILE='/usr/src/app/test-config.js' renovate --dry-run=full --print-config
    logging::info("Validating Renovate config");
    process::run_command_check_exit(
        Command::new("renovate")
            .args(["--dry-run=full", "--print-config"])
            .env("RENOVATE_CONFIG_FILE", "/usr/src/app/test-config.js"),
    )?;
    logging::info("Renovate config is valid");

    // printf 'started\n' >'/homelab/tmpfs/status.txt'
    status::started()?;

    // exec sleep infinity
    logging::info("Starting RenovateBot idle process");
    let mut supervisor = Supervisor::new(false)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
