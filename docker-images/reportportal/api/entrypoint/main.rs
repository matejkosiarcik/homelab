use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{endpoint, environment, healthcheck, logging, process, thread, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // RP_PROBE_ADDRESS="${RP_DB_URL#jdbc:postgresql://}"
    let database = environment::get("RP_DB_URL")?;
    let address = endpoint::postgres_jdbc_address(&database).to_owned();

    let mut threads = thread::Group::default();
    threads.launch("PostgreSQL", move || {
        logging::info("Waiting for PostgreSQL");
        let endpoint = r#"{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}"#;
        healthcheck::until_with_env(Duration::from_secs(90), &[endpoint], &[("RP_PROBE_ADDRESS", &address)])?;
        logging::info("PostgreSQL is available");
        Ok(())
    });
    threads.launch("RabbitMQ AMQP", || {
        logging::info("Waiting for RabbitMQ AMQP");
        healthcheck::until(Duration::from_secs(180), &[r#"{url: "tcp://${RP_AMQP_HOST}:${RP_AMQP_PORT}"}"#])?;
        logging::info("RabbitMQ AMQP is available");
        Ok(())
    });
    threads.launch("RabbitMQ management API", || {
        logging::info("Waiting for RabbitMQ management API");
        let endpoint = r#"{url: "http://${RP_AMQP_HOST}:${RP_AMQP_APIPORT}/api/overview", basicAuthUsername: "${RP_AMQP_APIUSER}", basicAuthPassword: "${RP_AMQP_APIPASS}"}"#;
        healthcheck::until(Duration::from_secs(180), &[endpoint])?;
        logging::info("RabbitMQ management API is available");
        Ok(())
    });
    threads.launch("ReportPortal jobs", || {
        logging::info("Waiting for ReportPortal jobs");
        healthcheck::until(Duration::from_secs(180), &[r#"{url: "${RP_JOBS_BASEURL}/health"}"#])?;
        logging::info("ReportPortal jobs is available");
        Ok(())
    });
    threads.join()?;

    // exec sh -c 'java ${JAVA_OPTS} -jar "${APP_DIR}"/service-api-*exec.jar'
    logging::info("Starting ReportPortal API");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("sh").args(["-c", r#"java ${JAVA_OPTS} -jar "${APP_DIR}"/service-api-*exec.jar"#]),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
