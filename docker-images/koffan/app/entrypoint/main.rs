use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/app/shopping-list'
    logging::info("Starting Koffan");
    process::exec_no_args("/app/shopping-list")
}
