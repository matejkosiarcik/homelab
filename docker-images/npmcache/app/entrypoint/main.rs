use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{environment, healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // until healthcheck --endpoint '{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'; do sleep 1; done
    logging::info("Waiting for Redis");
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}"#,
        ],
    )?;
    logging::info("Redis is available");

    // exec ncp --listen 0.0.0.0:8080 --redis-address 'rediss://redis:6379' --redis-password "${REDIS_PASSWORD}"
    let password = environment::get("REDIS_PASSWORD")?;
    logging::info("Starting npm cache");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("ncp").args([
        "--listen",
        "0.0.0.0:8080",
        "--redis-address",
        "rediss://redis:6379",
        "--redis-password",
        &password,
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
