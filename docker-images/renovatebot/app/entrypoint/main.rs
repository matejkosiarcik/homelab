use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, status, supervisor::Supervisor, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        "/homelab/logs/cron",
        "/homelab/logs/default",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    status::starting()?;

    logging::info("Validating Renovate config");
    process::run_command_check_exit(
        Command::new("renovate")
            .args(["--dry-run=full", "--print-config"])
            .env("RENOVATE_CONFIG_FILE", "/usr/src/app/test-config.js"),
    )?;
    logging::info("Renovate config is valid");

    status::started()?;

    logging::info("Starting RenovateBot idle process");
    let mut supervisor = Supervisor::new(false)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
