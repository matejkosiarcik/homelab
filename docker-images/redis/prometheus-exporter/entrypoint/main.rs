use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // until healthcheck --endpoint '{url: "${REDIS_ADDR}", username: "${REDIS_USER}", password: "${REDIS_PASSWORD}", timeout: "5s", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/prometheus-exporter/client.crt", tlsClientKey: "/homelab/certs/redis-client/prometheus-exporter/client.key"}'; do sleep 1; done
    logging::info("Waiting for Redis");
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "${REDIS_ADDR}", username: "${REDIS_USER}", password: "${REDIS_PASSWORD}", timeout: "5s", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/prometheus-exporter/client.crt", tlsClientKey: "/homelab/certs/redis-client/prometheus-exporter/client.key"}"#,
        ],
    )?;
    logging::info("Redis is available");

    // exec redis_exporter
    logging::info("Starting Redis Prometheus exporter");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut Command::new("redis_exporter"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
