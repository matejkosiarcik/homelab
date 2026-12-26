use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, status, supervisor::Supervisor, volume};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // printf 'starting\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    status::starting()?;

    // until healthcheck --endpoint '{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'; do sleep 1; done
    logging::info("Waiting for PostgreSQL");
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}"#,
        ],
    )?;
    logging::info("PostgreSQL is available");

    // '/entrypoint.sh' up
    logging::info("Starting ReportPortal migrations");
    process::run_check_exit("/entrypoint.sh", ["up"])?;

    // printf 'started\n' >'/homelab/tmpfs/status.txt'
    logging::info("Finished migrations");
    status::started()?;

    // exec sleep infinity
    let mut supervisor = Supervisor::new(false)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
