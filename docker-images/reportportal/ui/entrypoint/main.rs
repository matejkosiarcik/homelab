use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/entrypoint.sh'
    logging::info("Starting ReportPortal UI");
    process::exec_no_args("/entrypoint.sh")
}
