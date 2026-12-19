use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/bin/gatus'
    logging::info("Starting Gatus");
    process::exec_no_args("/usr/bin/gatus")
}
