use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/bin/ntfy' serve
    logging::info("Starting ntfy");
    process::exec("/usr/bin/ntfy", ["serve"])
}
