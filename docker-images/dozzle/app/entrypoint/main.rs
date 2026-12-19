use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/bin/dozzle'
    logging::info("Starting Dozzle");
    process::exec_no_args("/usr/bin/dozzle")
}
