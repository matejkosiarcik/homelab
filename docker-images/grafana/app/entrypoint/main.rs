use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/run.sh'
    logging::info("Starting Grafana");
    process::exec_no_args("/run.sh")
}
