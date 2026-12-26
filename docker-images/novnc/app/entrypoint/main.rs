use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{environment, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // Wait for the VNC backend to accept connections before starting the proxy
    logging::info("Checking VNC backend availability");
    let server = environment::get("VNC_SERVER")?;
    healthcheck::until(Duration::from_secs(30), &[r#"{url: "tcp://${VNC_SERVER}"}"#])?;
    logging::info("VNC backend is available");

    let username = environment::get("WEB_AUTH_USERNAME")?;
    let password = environment::get("WEB_AUTH_PASSWORD")?;

    // exec novnc_proxy --listen '0.0.0.0:6080' --vnc "${VNC_SERVER}" --file-only --web-auth --auth-plugin 'BasicHTTPAuth' --auth-source "${WEB_AUTH_USERNAME}:${WEB_AUTH_PASSWORD}"
    logging::info("Starting noVNC proxy");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("novnc_proxy").args([
        "--listen",
        "0.0.0.0:6080",
        "--vnc",
        &server,
        "--file-only",
        "--web-auth",
        "--auth-plugin",
        "BasicHTTPAuth",
        "--auth-source",
        &format!("{username}:{password}"),
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
