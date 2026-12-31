use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, envsubst, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

const CONFIG: &str = "/homelab/tmpfs/sockguard.yaml";
const PROXY_CA_FILE: &str = "/homelab/tls-certs/client/docker-socket-proxy/ca.pem";
const PROXY_CERT_FILE: &str = "/homelab/tls-certs/client/docker-socket-proxy/cert.pem";
const PROXY_KEY_FILE: &str = "/homelab/tls-certs/client/docker-socket-proxy/key.pem";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        "/homelab/tmpfs",
    ])?;

    volume::check_readonly_files(&[PROXY_CA_FILE, PROXY_CERT_FILE, PROXY_KEY_FILE])?;

    logging::info("Rendering config");
    envsubst::render_file("/homelab/sockguard.yaml", CONFIG)?;

    // Check rendered configuration syntax
    config::check_yaml(CONFIG)?;

    logging::info("Validating config");
    process::run_check_exit("sockguard", ["validate", "-c", CONFIG])?;
    logging::info("Config is valid");

    logging::info("Waiting for Docker socket proxy");
    let endpoint = format!(
        "{{url: 'https://docker-socket-proxy:2375/_ping', body: 'OK', \
        tlsServerCACert: '{PROXY_CA_FILE}', tlsClientCert: '{PROXY_CERT_FILE}', tlsClientKey: '{PROXY_KEY_FILE}'}}"
    );
    healthcheck::until(Duration::from_secs(90), &[&endpoint])?;
    logging::info("Docker socket proxy is available");

    logging::info("Starting Docker Sockguard");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("sockguard").args(["serve", "-c", CONFIG]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
