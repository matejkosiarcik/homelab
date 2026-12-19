use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/homelab/python-vendor/bin/libretranslate' --host 0.0.0.0 --port 5000 --ssl --debug --metrics
    logging::info("Starting LibreTranslate");
    process::exec(
        "/homelab/python-vendor/bin/libretranslate",
        ["--host", "0.0.0.0", "--port", "5000", "--ssl", "--debug", "--metrics"],
    )
}
