use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    // Check writable log directories
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // Wait for PostgreSQL before running migrations
    logging::info("Waiting for PostgreSQL");
    let endpoint = r#"{url: "postgres://${DB_HOST}:${DB_PORT}/${DB_DATABASE}", username: "${DB_USERNAME}", password: "${DB_PASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}"#;
    healthcheck::until(Duration::from_secs(90), &[endpoint])?;
    logging::info("PostgreSQL is available");

    // The upstream /init must run as PID 1, so it replaces the entrypoint instead of running under a supervisor
    logging::info("Starting Speedtest Tracker");
    process::exec_no_args("/init")
}
