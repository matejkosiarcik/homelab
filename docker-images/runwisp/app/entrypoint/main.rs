use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, environment, envsubst, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/data", "/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    logging::info("Waiting for Docker API through SockGuard");
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "https://docker-sockguard:2375/_ping", body: "OK", tlsServerCACert: "/homelab/tls-certs/client/docker-sockguard/ca.pem", tlsClientCert: "/homelab/tls-certs/client/docker-sockguard/cert.pem", tlsClientKey: "/homelab/tls-certs/client/docker-sockguard/key.pem"}"#,
        ],
    )?;
    logging::info("Docker API is available");

    // Render config file
    logging::info("Rendering config");
    let config = environment::get("RUNWISP_CONFIG")?;
    envsubst::render_file_with_mode("/homelab/runwisp.toml", &config, 0o600)?;
    config::check_toml(&config)?;
    logging::info("RunWisp config rendered successfully");

    logging::info("Validating RunWisp config");
    process::run_check_exit("runwisp", ["validate"])?;
    logging::info("RunWisp config is valid");

    logging::info("Starting RunWisp daemon");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("runwisp").args(["daemon"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
