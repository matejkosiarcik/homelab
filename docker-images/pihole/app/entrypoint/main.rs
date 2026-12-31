use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, logging, process, volume};
use std::{path::Path, process::Command};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // Check existing application configuration
    let config_file = Path::new("/etc/pihole/pihole.toml");
    if config_file.try_exists().context("inspect Pi-hole configuration")? {
        config::check_toml(config_file)?;
    }

    logging::info("Starting Pi-hole");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut Command::new("start.sh"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
