use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/app/shopping-list'
    logging::info("Starting Koffan");
    process::exec_no_args("/app/shopping-list")
}
