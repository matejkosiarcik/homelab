use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/usr/bin/node_exporter' '--path.rootfs=/host'
    logging::info("Starting Node Exporter");
    process::exec("/usr/bin/node_exporter", ["--path.rootfs=/host"])
}
