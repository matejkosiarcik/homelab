use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/opt/healthchecks/run.sh'
    logging::info("Starting Healthchecks");
    process::exec_no_args("/opt/healthchecks/run.sh")
}
