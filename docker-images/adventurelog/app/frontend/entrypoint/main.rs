use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // log INFO 'Waiting for AdventureLog backend'
    // timeout 30s sh -c 'until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do sleep 1; done' sh '{url: "${PUBLIC_SERVER_URL}"}'
    logging::info("Waiting for AdventureLog backend");
    healthcheck::until(Duration::from_secs(30), &[r#"{url: "${PUBLIC_SERVER_URL}"}"#])?;

    // log INFO 'AdventureLog backend is available'
    logging::info("AdventureLog backend is available");

    // exec '/usr/bin/node' 'start.js'
    logging::info("Starting AdventureLog frontend");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/usr/bin/node").args(["start.js"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
