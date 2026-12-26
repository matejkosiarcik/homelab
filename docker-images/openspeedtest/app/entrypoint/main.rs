use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;

const NGINX_CONFIG_DIRECTORY: &str = "/etc/nginx/conf.d";

#[entrypoint]
fn main() -> Result<()> {
    logging::info("Checking container mount points");
    volume::check_writable_directories(&[
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        NGINX_CONFIG_DIRECTORY,
    ])?;

    logging::info("Restoring runtime directories");
    files::copy_directory_contents("/homelab/original/etc/nginx/conf.d", NGINX_CONFIG_DIRECTORY)?;

    logging::info("Executing original entrypoint");
    logging::info("Starting OpenSpeedTest");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("/bin/sh").args(["/homelab/app/docker-entrypoint.sh", "/homelab/app/entrypoint.sh"]),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
