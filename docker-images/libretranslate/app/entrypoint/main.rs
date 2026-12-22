use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/homelab/python-vendor/bin/libretranslate' --host 0.0.0.0 --port 5000 --ssl --debug --metrics
    logging::info("Starting LibreTranslate");
    process::exec(
        "/homelab/python-vendor/bin/libretranslate",
        ["--host", "0.0.0.0", "--port", "5000", "--ssl", "--debug", "--metrics"],
    )
}
