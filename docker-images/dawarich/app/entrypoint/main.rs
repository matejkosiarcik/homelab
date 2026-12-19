use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, files, healthcheck, logging, process, volume};
use std::{process::Command, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/var/app/public'
    // check_volume_directory 'rw' '/var/app/storage'
    // check_volume_directory 'rw' '/var/app/tmp/imports/watched'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[
        "/var/app/public",
        "/var/app/storage",
        "/var/app/tmp/imports/watched",
        "/homelab/logs/healthcheck",
    ])?;

    // REDIS_URL="rediss://:${REDIS_PASSWORD}@redis:6379"
    // export REDIS_URL
    let redis_password = environment::get("REDIS_PASSWORD")?;
    let redis_url = format!("rediss://:{redis_password}@redis:6379");

    // log INFO 'Waiting for PostgreSQL and Redis'
    // timeout 90s sh -c '
    //     until healthcheck --endpoint "${1}" --endpoint "${2}" >"/dev/null" 2>&1; do
    //         sleep 1
    //     done
    // ' sh '<PostgreSQL endpoint>' '<Redis endpoint>'
    // log INFO 'PostgreSQL and Redis are available'
    logging::info("Waiting for PostgreSQL and Redis");
    let postgres_healthcheck = r#"{url: "postgres://${DATABASE_HOST}:${DATABASE_PORT}/${DATABASE_NAME}", username: "${DATABASE_USERNAME}", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}"#;
    let redis_healthcheck = r#"{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}"#;
    healthcheck::until(Duration::from_secs(90), &[postgres_healthcheck, redis_healthcheck])?;
    logging::info("PostgreSQL and Redis are available");

    // if [ "${MODE}" = sidekiq ]; then
    //     log INFO 'Waiting for Dawarich app'
    //     timeout 180s sh -c '
    //         until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
    //             sleep 1
    //         done
    //     ' sh '{url: "http://app-main:3000/api/v1/health", bodyJSON: ".status == \"ok\""}'
    //     log INFO 'Dawarich app is available'
    // fi
    let mode = environment::get("MODE");
    if mode.as_ref().is_ok_and(|mode| mode == "sidekiq") {
        logging::info("Waiting for Dawarich app");
        let app = r#"{url: "http://app-main:3000/api/v1/health", bodyJSON: '.status == "ok"'}"#;
        healthcheck::until(Duration::from_secs(180), &[app])?;
        logging::info("Dawarich app is available");
    }

    // mkdir -p '/var/app/db'
    // cp -R '/homelab/original/var/app/db/.' '/var/app/db'
    files::copy_directory_contents("/homelab/original/var/app/db", "/var/app/db")?;

    // if [ "${MODE}" = app ]; then
    //     log INFO 'Starting Dawarich web server'
    //     exec bash './docker/web-entrypoint.sh' './bin/dev' server -p 3000 -b ::
    // elif [ "${MODE}" = sidekiq ]; then
    //     log INFO 'Starting Dawarich Sidekiq'
    //     exec bash './docker/sidekiq-entrypoint.sh' sidekiq
    // else
    //     log ERROR "$(printf 'Unknown mode %s' "${MODE}")"
    //     exit 1
    // fi
    let mode = mode?;
    let mut command = Command::new("bash");
    command.env("REDIS_URL", redis_url);
    if mode == "app" {
        command.args([
            "./docker/web-entrypoint.sh",
            "./bin/dev",
            "server",
            "-p",
            "3000",
            "-b",
            "::",
        ]);
        logging::info("Starting Dawarich web server");
    } else if mode == "sidekiq" {
        command.args(["./docker/sidekiq-entrypoint.sh", "sidekiq"]);
        logging::info("Starting Dawarich Sidekiq");
    } else {
        bail!("Unknown mode {mode}");
    }
    process::exec_command(&mut command)
}
