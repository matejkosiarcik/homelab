use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::time::Duration;

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // log INFO 'Waiting for AdventureLog backend'
    // timeout 30s sh -c 'until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do sleep 1; done' sh '{url: "${PUBLIC_SERVER_URL}"}'
    logging::info("Waiting for AdventureLog backend");
    healthcheck::until(Duration::from_secs(30), &[r#"{url: "${PUBLIC_SERVER_URL}"}"#])?;

    // log INFO 'AdventureLog backend is available'
    logging::info("AdventureLog backend is available");

    // exec '/usr/bin/node' 'start.js'
    logging::info("Starting AdventureLog frontend");
    process::exec("/usr/bin/node", ["start.js"])
}
