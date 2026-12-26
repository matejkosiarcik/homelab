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
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;
    status::starting()?;

    let mut supervisor = Supervisor::new(false)?;
    logging::info("Starting Jellyfin");
    supervisor.start_main(&mut Command::new("/jellyfin/jellyfin"))?;
    supervisor.spawn_worker("Jellyfin setup", WorkerLifetime::Finite, utils::setup)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
