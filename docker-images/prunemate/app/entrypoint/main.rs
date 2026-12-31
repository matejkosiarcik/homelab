use entrypoint_utils::prelude::*;
use entrypoint_utils::{config, environment, logging, process, supervisor::Supervisor, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    // Check writable application directories
    volume::check_writable_directories(&[
        "/homelab/data",
        "/homelab/logs/app",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // Check the application configuration
    logging::info("Validating PruneMate config file");
    volume::check_readonly_files(&["/homelab/config.json"])?;
    config::check_json("/homelab/config.json")?;
    logging::info("PruneMate config is valid");

    // Require application authentication
    environment::check_multiple(["PRUNEMATE_API_KEY", "PRUNEMATE_AUTH_PASSWORD_HASH", "PRUNEMATE_SECRET"])?;

    // Start PruneMate
    let mut supervisor = Supervisor::new(false)?;
    logging::info("Starting PruneMate");
    supervisor.start_main_forwarding(Command::new("python3").arg("/app/prunemate.py"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
