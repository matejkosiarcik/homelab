use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/nodejs/bin/node' '/homelab/dist/main.js'
    logging::info("Starting OwnTracks Decryptor");
    process::exec("/nodejs/bin/node", ["/homelab/dist/main.js"])
}
