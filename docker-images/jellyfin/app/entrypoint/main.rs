use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/jellyfin/jellyfin'
    logging::info("Starting Jellyfin");
    process::exec_no_args("/jellyfin/jellyfin")
}
