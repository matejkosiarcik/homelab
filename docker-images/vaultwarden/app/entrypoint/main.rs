use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/start.sh'
    logging::info("Starting Vaultwarden");
    process::exec_no_args("/start.sh")
}
