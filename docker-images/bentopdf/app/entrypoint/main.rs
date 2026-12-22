use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec nginx -e stderr -g 'daemon off;'
    logging::info("Starting BentoPDF Nginx");
    process::exec("nginx", ["-e", "stderr", "-g", "daemon off;"])
}
