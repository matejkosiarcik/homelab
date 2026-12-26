use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec /usr/local/bin/containerboot
    logging::info("Starting Tailscale");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut Command::new("/usr/local/bin/containerboot"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
