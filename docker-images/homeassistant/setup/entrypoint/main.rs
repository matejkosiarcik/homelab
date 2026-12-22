use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::time::Duration;

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // timeout 60s sh -c 'until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do sleep 2; done' sh "{url: 'http://app:8123', noRedirect: true, status: '200,302'}"
    logging::info("Waiting for the Home Assistant app");
    healthcheck::until(Duration::from_secs(60), &["{url: 'http://app:8123', noRedirect: true, status: '200,302'}"])?;
    logging::info("Home Assistant app is ready");

    // exec '/nodejs/bin/node' '/homelab/dist/main.js'
    logging::info("Starting Home Assistant setup");
    process::exec("/nodejs/bin/node", ["/homelab/dist/main.js"])
}
