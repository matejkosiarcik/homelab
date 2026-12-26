use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{environment, healthcheck, logging, process, thread, volume, wait};
use std::process::Command;
use std::time::Duration;

const TAILSCALED_SOCKET: &str = "/homelab/socket/tailscaled.sock";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    let mut threads = thread::Group::default();
    threads.launch("Tailscale", || {
        logging::info("Waiting for Tailscale");
        healthcheck::until(Duration::from_secs(90), &[r#"{url: 'http://app-tailnet:9002/healthz', timeout: '5s'}"#])?;
        logging::info("Tailscale is available");
        Ok(())
    });
    threads.launch("Tailscale socket", || {
        logging::info("Waiting for Tailscale socket");
        wait::until_exists(Duration::from_secs(90), TAILSCALED_SOCKET)
            .context("socket did not become available within 90 seconds")?;
        logging::info("Tailscale socket is available");
        Ok(())
    });
    threads.join()?;

    // exec tailscale --socket=/homelab/socket/tailscaled.sock web --listen=0.0.0.0:8088 --origin="${HOMELAB_APP_EXTERNAL_URL}"
    let origin = environment::get("HOMELAB_APP_EXTERNAL_URL")?;
    let socket_argument = format!("--socket={TAILSCALED_SOCKET}");
    let origin_argument = format!("--origin={origin}");
    logging::info("Starting Tailscale Web UI");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("tailscale").args([
        socket_argument.as_str(),
        "web",
        "--listen=0.0.0.0:8088",
        origin_argument.as_str(),
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
