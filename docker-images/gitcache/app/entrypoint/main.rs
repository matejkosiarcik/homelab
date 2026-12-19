use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}" --endpoint "${2}" >"/dev/null" 2>&1; do sleep 1; done' sh '{url: "postgres://postgres:5432/database", username: "postgres", password: "${PGPASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}' '{url: "rediss://redis:6379", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'
    logging::info("Waiting for PostgreSQL and Redis");
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "postgres://postgres:5432/database", username: "postgres", password: "${PGPASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}"#,
            r#"{url: "rediss://redis:6379", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}"#,
        ],
    )?;
    logging::info("PostgreSQL and Redis are available");

    // exec '/nodejs/bin/node' '/homelab/dist/main.js'
    logging::info("Starting GitCache");
    process::exec("/nodejs/bin/node", ["/homelab/dist/main.js"])
}
