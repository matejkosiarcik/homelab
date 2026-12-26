use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    logging::info("Waiting for PostgreSQL");

    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}"#,
        ],
    )?;

    logging::info("PostgreSQL is available");

    logging::info("Starting AdventureLog backend");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/code/entrypoint.sh").args([
        "supervisord",
        "-c",
        "/etc/supervisor/conf.d/supervisord.conf",
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
