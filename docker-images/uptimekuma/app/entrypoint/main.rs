use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/bin/dumb-init' -- node 'server/server.js'
    logging::info("Starting Uptime Kuma");
    process::exec("/usr/bin/dumb-init", ["--", "node", "server/server.js"])
}
