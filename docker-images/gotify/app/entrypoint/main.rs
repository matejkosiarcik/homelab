use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/app/gotify-app' serve
    logging::info("Starting Gotify");
    process::exec("/app/gotify-app", ["serve"])
}
