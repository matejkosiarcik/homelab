use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec '/usr/local/bin/entrypoint.sh'
    logging::info("Starting Sockpuppet Browser");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut Command::new("/usr/local/bin/entrypoint.sh"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
