use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // Check application configuration
    config::check_json("/homelab/healthchecks.json")?;

    logging::info("Waiting for the Healthchecks app");
    healthcheck::until(Duration::from_secs(60), &["{url: 'http://app:8000/api/v3/status', status: '200,400'}"])?;
    logging::info("Healthchecks app is ready");

    logging::info("Starting Healthchecks setup");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut Command::new("/homelab/setup"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
