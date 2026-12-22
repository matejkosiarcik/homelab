use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/usr/local/bin/entrypoint.sh'
    logging::info("Starting Sockpuppet Browser");
    process::exec_no_args("/usr/local/bin/entrypoint.sh")
}
