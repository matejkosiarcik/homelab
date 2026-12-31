use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // Check application configuration
    config::check_yaml("/etc/ntfy/server.yml")?;

    logging::info("Starting ntfy");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/usr/bin/ntfy").args(["serve"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
