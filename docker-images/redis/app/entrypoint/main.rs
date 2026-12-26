use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{envsubst, logging, process, volume};
use std::process::Command;

const CONFIG: &str = "/homelab/tmpfs/redis.conf";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/data'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/data", "/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // envsubst -no-digit -no-unset -no-empty -i '/homelab/redis.conf' -o '/homelab/tmpfs/redis.conf'
    envsubst::render_file("/homelab/redis.conf", CONFIG)?;

    // exec redis-server '/homelab/tmpfs/redis.conf'
    logging::info("Starting Redis");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("redis-server").args([CONFIG]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
