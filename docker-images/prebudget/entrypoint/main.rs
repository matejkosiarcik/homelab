use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec node '/homelab/dist/main.js'
    logging::info("Starting PreBudget");
    process::exec("node", ["/homelab/dist/main.js"])
}
