use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/opt/healthchecks/run.sh'
    logging::info("Starting Healthchecks");
    process::exec_no_args("/opt/healthchecks/run.sh")
}
