use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec nginx -e stderr -g 'daemon off;'
    logging::info("Starting BentoPDF Nginx");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("nginx").args(["-e", "stderr", "-g", "daemon off;"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
