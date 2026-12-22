use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec /usr/local/bin/containerboot
    logging::info("Starting Tailscale");
    process::exec_no_args("/usr/local/bin/containerboot")
}
