use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume, wait};
use std::process::Command;
use std::time::Duration;

const UNBOUND_SOCKET: &str = "/homelab/sock/unbound.sock";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/sock", "/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    logging::info("Checking Unbound socket availability");
    wait::exit_on_timeout(
        wait::until_exists(Duration::from_secs(30), UNBOUND_SOCKET),
        "Unbound socket did not become available",
    );
    logging::info("Unbound socket is available");

    logging::info("Starting Unbound Prometheus exporter");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("unbound_exporter").args(["-unbound.host", &format!("unix://{UNBOUND_SOCKET}")]),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
