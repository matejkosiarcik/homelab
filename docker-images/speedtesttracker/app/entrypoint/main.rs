use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // The upstream /init must run as PID 1, so it replaces the entrypoint instead of running under a supervisor
    // exec '/init'
    logging::info("Starting Speedtest Tracker");
    process::exec_no_args("/init")
}
