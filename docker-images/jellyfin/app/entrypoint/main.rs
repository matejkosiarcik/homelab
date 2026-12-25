use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    logging, process, status,
    supervisor::{Supervisor, WorkerLifetime},
    volume,
};
use std::process::Command;

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;
    status::starting()?;

    logging::info("Starting Jellyfin");
    let code = Supervisor::default().run(&mut Command::new("/jellyfin/jellyfin"), |supervisor| {
        supervisor.spawn_worker("Jellyfin setup", WorkerLifetime::Finite, utils::setup)
    })?;
    process::exit_on_failure(code)
}
