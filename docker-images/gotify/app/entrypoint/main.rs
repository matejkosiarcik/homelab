use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/app/gotify-app' serve
    logging::info("Starting Gotify");
    process::exec("/app/gotify-app", ["serve"])
}
