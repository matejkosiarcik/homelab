use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{healthcheck, logging, process, thread, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    let mut threads = thread::Group::default();
    threads.launch("PostgreSQL", || {
        logging::info("Waiting for PostgreSQL");
        let endpoint = r#"{url: "postgres://postgres:5432/database", username: "postgres", password: "${PGPASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}"#;
        healthcheck::until(Duration::from_secs(90), &[endpoint])?;
        logging::info("PostgreSQL is available");
        Ok(())
    });
    threads.launch("Redis", || {
        logging::info("Waiting for Redis");
        let endpoint = r#"{url: "rediss://redis:6379", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}"#;
        healthcheck::until(Duration::from_secs(90), &[endpoint])?;
        logging::info("Redis is available");
        Ok(())
    });
    threads.join()?;

    // exec '/nodejs/bin/node' '/homelab/dist/main.js'
    logging::info("Starting GitCache");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/nodejs/bin/node").args(["/homelab/dist/main.js"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
