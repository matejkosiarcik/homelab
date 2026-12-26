use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, status, supervisor::Supervisor, volume};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    status::starting()?;

    logging::info("Waiting for PostgreSQL");
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}"#,
        ],
    )?;
    logging::info("PostgreSQL is available");

    logging::info("Starting ReportPortal migrations");
    process::run_check_exit("/entrypoint.sh", ["up"])?;

    logging::info("Finished migrations");
    status::started()?;

    let mut supervisor = Supervisor::new(false)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
