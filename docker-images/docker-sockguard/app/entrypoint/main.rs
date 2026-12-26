use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{envsubst, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

const CONFIG: &str = "/homelab/tmpfs/sockguard.yaml";
const PROXY_CA_FILE: &str = "/homelab/tls-certs/client/docker-socket-proxy/ca.pem";
const PROXY_CERT_FILE: &str = "/homelab/tls-certs/client/docker-socket-proxy/cert.pem";
const PROXY_KEY_FILE: &str = "/homelab/tls-certs/client/docker-socket-proxy/key.pem";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/homelab/tmpfs'
    volume::check_writable_directories(&[
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        "/homelab/tmpfs",
    ])?;

    // check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/ca.pem'
    // check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/cert.pem'
    // check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/key.pem'
    volume::check_readonly_files(&[PROXY_CA_FILE, PROXY_CERT_FILE, PROXY_KEY_FILE])?;

    // log INFO 'Rendering config'
    // config_in='/homelab/sockguard.yaml'
    // config_out='/homelab/tmpfs/sockguard.yaml'
    // envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}"
    logging::info("Rendering config");
    envsubst::render_file("/homelab/sockguard.yaml", CONFIG)?;

    // log INFO 'Validating config'
    // sockguard validate -c "${config_out}"
    // log INFO 'Config is valid'
    logging::info("Validating config");
    process::run_check_exit("sockguard", ["validate", "-c", CONFIG])?;
    logging::info("Config is valid");

    // log INFO 'Waiting for Docker socket proxy'
    // if timeout 90 sh -c '
    //     until healthcheck --endpoint "{url: '\''https://docker-socket-proxy:2375/_ping'\'', body: '\''OK'\'', tlsServerCACert: '\''/homelab/tls-certs/client/docker-socket-proxy/ca.pem'\'', tlsClientCert: '\''/homelab/tls-certs/client/docker-socket-proxy/cert.pem'\'', tlsClientKey: '\''/homelab/tls-certs/client/docker-socket-proxy/key.pem'\''}" >"/dev/null" 2>&1; do
    //         sleep 1
    //     done
    // '; then
    //     log INFO 'Docker socket proxy is available'
    // else
    //     timeout_status="${?}"
    //     log ERROR 'Docker socket proxy did not become available'
    //     exit "${timeout_status}"
    // fi
    logging::info("Waiting for Docker socket proxy");
    let endpoint = format!(
        "{{url: 'https://docker-socket-proxy:2375/_ping', body: 'OK', \
        tlsServerCACert: '{PROXY_CA_FILE}', tlsClientCert: '{PROXY_CERT_FILE}', tlsClientKey: '{PROXY_KEY_FILE}'}}"
    );
    healthcheck::until(Duration::from_secs(90), &[&endpoint])?;
    logging::info("Docker socket proxy is available");

    // log INFO 'Starting Docker Sockguard'
    // exec sockguard serve -c "${config_out}"
    logging::info("Starting Docker Sockguard");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("sockguard").args(["serve", "-c", CONFIG]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
