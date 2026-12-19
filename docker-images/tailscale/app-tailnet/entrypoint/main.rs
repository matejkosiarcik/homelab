use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec /usr/local/bin/containerboot
    logging::info("Starting Tailscale");
    process::exec_no_args("/usr/local/bin/containerboot")
}
