use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    // Check writable log directories
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // Validate the versioned Tailscale configuration as JSON
    config::check_directory("/homelab/config", &["hujson"], |path| config::check_json(path))?;

    // Start Tailscale
    logging::info("Starting Tailscale");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut Command::new("/usr/local/bin/containerboot"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
