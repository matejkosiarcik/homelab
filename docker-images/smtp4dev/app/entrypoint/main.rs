use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/bin/dotnet' '/app/Rnwood.Smtp4dev.dll'
    logging::info("Starting smtp4dev");
    process::exec("/usr/bin/dotnet", ["/app/Rnwood.Smtp4dev.dll"])
}
