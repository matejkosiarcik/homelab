use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    logging::info("Waiting for AdventureLog backend");
    healthcheck::until(Duration::from_secs(30), &[r#"{url: "${PUBLIC_SERVER_URL}"}"#])?;

    logging::info("AdventureLog backend is available");

    logging::info("Starting AdventureLog frontend");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/usr/bin/node").args(["start.js"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
