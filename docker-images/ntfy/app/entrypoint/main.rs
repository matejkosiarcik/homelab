use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/usr/bin/ntfy' serve
    logging::info("Starting ntfy");
    process::exec("/usr/bin/ntfy", ["serve"])
}
