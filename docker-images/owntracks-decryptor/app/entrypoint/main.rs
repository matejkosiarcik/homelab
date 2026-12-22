use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/nodejs/bin/node' '/homelab/dist/main.js'
    logging::info("Starting OwnTracks Decryptor");
    process::exec("/nodejs/bin/node", ["/homelab/dist/main.js"])
}
