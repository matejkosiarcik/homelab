use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, files, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        "/homelab/logs/default/logs",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    files::copy_directory_contents("/homelab/original/app/.next/server/pages", "/app/.next/server/pages")?;

    files::copy_directory_contents("/homelab/config", "/app/config")?;

    // Check application configuration
    config::check_directory("/homelab/config", &["yaml", "yml"], |path| config::check_yaml(path))?;

    logging::info("Starting Homepage");
    let mut supervisor = Supervisor::new(false)?;
    supervisor
        .start_main_forwarding(Command::new("/usr/local/bin/docker-entrypoint.sh").args(["node", "server.js"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
