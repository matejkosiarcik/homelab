use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{environment, files, healthcheck, logging, process, thread, volume};
use std::{process::Command, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        "/var/app/public",
        "/var/app/storage",
        "/var/app/tmp/imports/watched",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    let redis_password = environment::get("REDIS_PASSWORD")?;
    let redis_url = format!("rediss://:{redis_password}@redis:6379");

    let mut threads = thread::Group::default();
    threads.launch("PostgreSQL", || {
        logging::info("Waiting for PostgreSQL");
        let endpoint = r#"{url: "postgres://${DATABASE_HOST}:${DATABASE_PORT}/${DATABASE_NAME}", username: "${DATABASE_USERNAME}", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}"#;
        healthcheck::until(Duration::from_secs(90), &[endpoint])?;
        logging::info("PostgreSQL is available");
        Ok(())
    });
    threads.launch("Redis", || {
        logging::info("Waiting for Redis");
        let endpoint = r#"{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}"#;
        healthcheck::until(Duration::from_secs(90), &[endpoint])?;
        logging::info("Redis is available");
        Ok(())
    });

    let mode = environment::get("MODE");
    if mode.as_ref().is_ok_and(|mode| mode == "sidekiq") {
        threads.launch("Dawarich app", || {
            logging::info("Waiting for Dawarich app");
            let endpoint = r#"{url: "http://app-main:3000/api/v1/health", bodyJSON: '.status == "ok"'}"#;
            healthcheck::until(Duration::from_secs(180), &[endpoint])?;
            logging::info("Dawarich app is available");
            Ok(())
        });
    }
    threads.join()?;

    files::copy_directory_contents("/homelab/original/var/app/db", "/var/app/db")?;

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
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut command)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
