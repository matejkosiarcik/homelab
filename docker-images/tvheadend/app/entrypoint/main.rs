use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/init'
    logging::info("Starting Tvheadend");
    process::exec_no_args("/init")
}
