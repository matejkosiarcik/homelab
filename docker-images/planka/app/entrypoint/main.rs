use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, volume};
use std::{process::Command, time::Duration};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/app/data'
    // check_volume_directory 'rw' '/app/logs'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/app/data", "/app/logs", "/homelab/logs/healthcheck"])?;

    // DATABASE_URL="postgresql://postgres:${DATABASE_PASSWORD}@postgres/database"
    let password = environment::get("DATABASE_PASSWORD")?;

    // Wait for PostgreSQL before running the upstream entrypoint
    logging::info("Waiting for PostgreSQL");
    healthcheck::until(
        Duration::from_secs(90),
        &[
            r#"{url: "postgres://postgres/database", username: "postgres", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}"#,
        ],
    )?;
    logging::info("PostgreSQL is available");

    // exec '/usr/local/bin/docker-entrypoint.sh' './start.sh'
    logging::info("Starting Planka");
    process::exec_command(
        Command::new("/usr/local/bin/docker-entrypoint.sh")
            .arg("./start.sh")
            .env("DATABASE_URL", format!("postgresql://postgres:{password}@postgres/database")),
    )
}
