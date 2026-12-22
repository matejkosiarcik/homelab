use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/usr/bin/dotnet' '/app/Rnwood.Smtp4dev.dll'
    logging::info("Starting smtp4dev");
    process::exec("/usr/bin/dotnet", ["/app/Rnwood.Smtp4dev.dll"])
}
