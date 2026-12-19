use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/local/bin/entrypoint.sh'
    logging::info("Starting Sockpuppet Browser");
    process::exec_no_args("/usr/local/bin/entrypoint.sh")
}
