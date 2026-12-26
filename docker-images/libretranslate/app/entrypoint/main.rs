use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec '/homelab/python-vendor/bin/libretranslate' --host 0.0.0.0 --port 5000 --ssl --debug --metrics
    logging::info("Starting LibreTranslate");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/homelab/python-vendor/bin/libretranslate").args([
        "--host",
        "0.0.0.0",
        "--port",
        "5000",
        "--ssl",
        "--debug",
        "--metrics",
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
