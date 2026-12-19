use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/jellyfin/jellyfin'
    logging::info("Starting Jellyfin");
    process::exec_no_args("/jellyfin/jellyfin")
}
