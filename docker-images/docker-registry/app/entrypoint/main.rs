use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{config, envsubst, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

const CONFIG: &str = "/homelab/tmpfs/config.yml";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        "/var/lib/registry",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    logging::info("Waiting for Redis to be available");
    let endpoint = r#"{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}"#;
    healthcheck::until(Duration::from_secs(90), &[endpoint])?;
    logging::info("Redis is available");

    envsubst::render_file("/homelab/config.yml", CONFIG)?;

    // Check rendered configuration syntax
    config::check_yaml(CONFIG)?;

    logging::info("Starting Docker Registry");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("registry").args(["serve", CONFIG]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
