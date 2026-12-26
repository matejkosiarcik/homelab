use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{
    files, logging, process, volume,
    wait::{self, Cancellation},
};
use std::process::Command;
use std::{path::Path, time::Duration};

const DATA_DIRECTORY: &str = "/homelab/data";

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/data'
    volume::check_readonly_directory(DATA_DIRECTORY)?;

    // check_volume_directory 'rw' '/homelab/cache'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/homelab/tmpfs'
    volume::check_writable_directories(&[
        "/homelab/cache",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        "/homelab/tmpfs",
    ])?;

    // mkdir -m 0700 '/homelab/tmpfs/dynamic'
    files::create_directory_with_mode("/homelab/tmpfs/dynamic", 0o700)?;

    // Wait for backend
    logging::info("Waiting for SmokePing backend");
    let timeout = Cancellation::with_timeout(Duration::from_secs(30));
    wait::until(&timeout, Duration::from_secs(1), |cancellation| {
        if utils::contains_rrd_file(Path::new(DATA_DIRECTORY), cancellation)? {
            Ok(())
        } else {
            bail!("no RRD file found")
        }
    })
    .context("SmokePing backend did not become available within 30 seconds")?;
    logging::info("SmokePing backend is available");

    // exec lighttpd -D -f '/etc/lighttpd/lighttpd.conf'
    logging::info("Starting Lighttpd");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("lighttpd").args(["-D", "-f", "/etc/lighttpd/lighttpd.conf"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
