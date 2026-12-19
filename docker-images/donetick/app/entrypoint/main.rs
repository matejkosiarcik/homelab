use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/donetick'
    logging::info("Starting Donetick");
    process::exec_no_args("/donetick")
}
