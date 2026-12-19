use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/bin/node_exporter' '--path.rootfs=/host'
    logging::info("Starting Node Exporter");
    process::exec("/usr/bin/node_exporter", ["--path.rootfs=/host"])
}
