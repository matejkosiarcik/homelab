use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/usr/bin/dumb-init' -- node 'server/server.js'
    logging::info("Starting Uptime Kuma");
    process::exec("/usr/bin/dumb-init", ["--", "node", "server/server.js"])
}
