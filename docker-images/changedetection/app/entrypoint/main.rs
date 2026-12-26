use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{endpoint, environment, healthcheck, logging, process, volume};
use std::{process::Command, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    let driver = environment::get("PLAYWRIGHT_DRIVER_URL")?;

    let address = endpoint::tcp_address(&driver, "wss", "80", "443");

    logging::info("Waiting for Playwright browser");
    healthcheck::until_with_env(
        Duration::from_secs(90),
        &[r#"{url: "tcp://${PLAYWRIGHT_PROBE_ADDRESS}"}"#],
        &[("PLAYWRIGHT_PROBE_ADDRESS", &address)],
    )?;
    logging::info("Playwright browser is available");

    logging::info("Starting Changedetection");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("/docker-entrypoint.sh")
            .args(["python", "./changedetection.py", "-d", "/datastore"])
            .env("PLAYWRIGHT_PROBE_ADDRESS", address),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
