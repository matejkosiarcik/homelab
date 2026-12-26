use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;

const NGINX_CONFIG_DIRECTORY: &str = "/etc/nginx/conf.d";

#[entrypoint]
fn main() -> Result<()> {
    // log INFO 'Checking container mount points'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/etc/nginx/conf.d'
    logging::info("Checking container mount points");
    volume::check_writable_directories(&[
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        NGINX_CONFIG_DIRECTORY,
    ])?;

    // log INFO 'Restoring runtime directories'
    // cp -R '/homelab/original/etc/nginx/conf.d/.' '/etc/nginx/conf.d'
    logging::info("Restoring runtime directories");
    files::copy_directory_contents("/homelab/original/etc/nginx/conf.d", NGINX_CONFIG_DIRECTORY)?;

    // log INFO 'Executing original entrypoint'
    // exec '/bin/sh' '/homelab/app/docker-entrypoint.sh' '/homelab/app/entrypoint.sh'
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
