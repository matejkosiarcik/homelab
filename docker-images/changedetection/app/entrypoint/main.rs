use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{endpoint, environment, healthcheck, logging, process, volume};
use std::{process::Command, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // if [ -z "${PLAYWRIGHT_DRIVER_URL:-}" ]; then exit 1; fi
    let driver = environment::get("PLAYWRIGHT_DRIVER_URL")?;

    // PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_DRIVER_URL#*://}"
    // PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%/*}"
    // PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%\?*}"
    // PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%\#*}"
    // PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS##*@}"
    // case "${PLAYWRIGHT_DRIVER_URL}" in wss://*) PLAYWRIGHT_PROBE_PORT=443 ;; *) PLAYWRIGHT_PROBE_PORT=80 ;; esac
    // case "${PLAYWRIGHT_PROBE_ADDRESS}" in \[*\]) PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS}:${PLAYWRIGHT_PROBE_PORT}" ;; *:*) ;; *) PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS}:${PLAYWRIGHT_PROBE_PORT}" ;; esac
    // export PLAYWRIGHT_PROBE_ADDRESS
    let address = endpoint::tcp_address(&driver, "wss", "80", "443");

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}"; do sleep 1; done' sh '{url: "tcp://${PLAYWRIGHT_PROBE_ADDRESS}"}'
    logging::info("Waiting for Playwright browser");
    healthcheck::until_with_env(
        Duration::from_secs(90),
        &[r#"{url: "tcp://${PLAYWRIGHT_PROBE_ADDRESS}"}"#],
        &[("PLAYWRIGHT_PROBE_ADDRESS", &address)],
    )?;
    logging::info("Playwright browser is available");

    // exec '/docker-entrypoint.sh' python './changedetection.py' -d '/datastore'
    logging::info("Starting Changedetection");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("/docker-entrypoint.sh")
            .args(["python", "./changedetection.py", "-d", "/datastore"])
            .env("PLAYWRIGHT_PROBE_ADDRESS", address),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
