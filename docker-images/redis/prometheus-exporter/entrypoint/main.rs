use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::time::Duration;

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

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
    process::exec_no_args("redis_exporter")
}
