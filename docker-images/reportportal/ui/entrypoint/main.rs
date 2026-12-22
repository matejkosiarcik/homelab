use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/entrypoint.sh'
    logging::info("Starting ReportPortal UI");
    process::exec_no_args("/entrypoint.sh")
}
