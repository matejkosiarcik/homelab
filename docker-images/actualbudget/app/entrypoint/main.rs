use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/nodejs/bin/node' '/homelab/app/app.js'
    logging::info("Starting ActualBudget");
    process::exec("/nodejs/bin/node", ["/homelab/app/app.js"])
}
