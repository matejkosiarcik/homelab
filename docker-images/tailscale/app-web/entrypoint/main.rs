use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, volume, wait};
use std::time::Duration;

const TAILSCALED_SOCKET: &str = "/homelab/socket/tailscaled.sock";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // until healthcheck --endpoint "{url: 'http://app-tailnet:9002/healthz', timeout: '5s'}"; do sleep 1; done
    logging::info("Waiting for Tailscale");
    healthcheck::until(Duration::from_secs(90), &[r#"{url: 'http://app-tailnet:9002/healthz', timeout: '5s'}"#])?;
    logging::info("Tailscale is available");

    // until [ -e '/homelab/socket/tailscaled.sock' ]; do sleep 1; done
    logging::info("Waiting for Tailscale socket");
    wait::until_exists(Duration::from_secs(90), TAILSCALED_SOCKET)
        .context("Tailscale socket did not become available within 90 seconds")?;
    logging::info("Tailscale socket is available");

    // exec tailscale --socket=/homelab/socket/tailscaled.sock web --listen=0.0.0.0:8088 --origin="${HOMELAB_APP_EXTERNAL_URL}"
    let origin = environment::get("HOMELAB_APP_EXTERNAL_URL")?;
    let socket_argument = format!("--socket={TAILSCALED_SOCKET}");
    let origin_argument = format!("--origin={origin}");
    logging::info("Starting Tailscale Web UI");
    process::exec(
        "tailscale",
        [
            socket_argument.as_str(),
            "web",
            "--listen=0.0.0.0:8088",
            origin_argument.as_str(),
        ],
    )
}
