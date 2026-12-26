use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/default/logs'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[
        "/homelab/logs/default/logs",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // mkdir -p '/app/.next/server/pages'
    // cp -R '/homelab/original/app/.next/server/pages/.' '/app/.next/server/pages'
    files::copy_directory_contents("/homelab/original/app/.next/server/pages", "/app/.next/server/pages")?;

    // mkdir -p '/app/config'
    // cp -R '/homelab/config/.' '/app/config'
    files::copy_directory_contents("/homelab/config", "/app/config")?;

    // exec '/usr/local/bin/docker-entrypoint.sh' node 'server.js'
    logging::info("Starting Homepage");
    let mut supervisor = Supervisor::new(false)?;
    supervisor
        .start_main_forwarding(Command::new("/usr/local/bin/docker-entrypoint.sh").args(["node", "server.js"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
