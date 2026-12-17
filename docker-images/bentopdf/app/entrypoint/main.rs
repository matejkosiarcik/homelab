use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec nginx -e stderr -g 'daemon off;'
    logging::info("Starting BentoPDF Nginx");
    process::exec("nginx", ["-e", "stderr", "-g", "daemon off;"])
}
