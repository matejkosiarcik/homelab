use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    config, logging, process, status,
    supervisor::{Supervisor, WorkerLifetime},
    volume,
};
use std::{path::Path, process::Command};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // Check existing application configuration
    let config_file = Path::new(utils::CONFIG_FILE);
    if config_file.try_exists().context("inspect Jellyfin configuration")? {
        config::check_xml(config_file)?;
    }

    status::starting()?;

    let mut supervisor = Supervisor::new(false)?;
    logging::info("Starting Jellyfin");
    supervisor.start_main(&mut Command::new("/jellyfin/jellyfin"))?;
    supervisor.spawn_worker("Jellyfin setup", WorkerLifetime::Finite, utils::setup)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
