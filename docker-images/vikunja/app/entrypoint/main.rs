use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/app/vikunja/vikunja'
    logging::info("Starting Vikunja");
    process::exec_no_args("/app/vikunja/vikunja")
}
