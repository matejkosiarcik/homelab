use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // printf '%s\n' 'Waiting for PostgreSQL' >&2
    logging::info("Waiting for PostgreSQL");

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do sleep 1; done' sh '{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}"#,
        ],
    )?;

    // printf '%s\n' 'PostgreSQL is available' >&2
    logging::info("PostgreSQL is available");

    // exec '/code/entrypoint.sh' supervisord -c '/etc/supervisor/conf.d/supervisord.conf'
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
