use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{envsubst, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

const CONFIG: &str = "/homelab/tmpfs/config.yml";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/var/lib/registry'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[
        "/var/lib/registry",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // timeout 90s sh -c 'until healthcheck --endpoint ...; do sleep 1; done'
    logging::info("Waiting for Redis to be available");
    let endpoint = r#"{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}"#;
    healthcheck::until(Duration::from_secs(90), &[endpoint])?;
    logging::info("Redis is available");

    // envsubst -no-digit -no-unset -no-empty -i '/homelab/config.yml' -o '/homelab/tmpfs/config.yml'
    envsubst::render_file("/homelab/config.yml", CONFIG)?;

    // exec registry serve "${registry_config_output_file}"
    logging::info("Starting Docker Registry");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("registry").args(["serve", CONFIG]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
