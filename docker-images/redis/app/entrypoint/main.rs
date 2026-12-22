use entrypoint_utils::prelude::*;
use entrypoint_utils::{envsubst, logging, process, volume};

mod utils;

const CONFIG: &str = "/homelab/tmpfs/redis.conf";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/data'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/data", "/homelab/logs/healthcheck"])?;

    // envsubst -no-digit -no-unset -no-empty -i '/homelab/redis.conf' -o '/homelab/tmpfs/redis.conf'
    envsubst::render_file("/homelab/redis.conf", CONFIG)?;

    // exec redis-server '/homelab/tmpfs/redis.conf'
    logging::info("Starting Redis");
    process::exec("redis-server", [CONFIG])
}
