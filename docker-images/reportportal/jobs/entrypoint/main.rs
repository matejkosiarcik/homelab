use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, volume};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // RP_PROBE_ADDRESS="${RP_DB_URL#jdbc:postgresql://}"
    let database = environment::get("RP_DB_URL")?;
    let address = database
        .strip_prefix("jdbc:postgresql://")
        .unwrap_or(&database)
        .split_once('?')
        .map_or_else(
            || {
                database
                    .strip_prefix("jdbc:postgresql://")
                    .unwrap_or(&database)
                    .to_owned()
            },
            |(address, _)| address.to_owned(),
        );

    // until healthcheck --endpoint '{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}'; do sleep 1; done
    logging::info("Waiting for PostgreSQL");
    healthcheck::until_with_env(
        Duration::from_secs(90),
        &[
            r#"{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}"#,
        ],
        &[("RP_PROBE_ADDRESS", &address)],
    )?;
    logging::info("PostgreSQL is available");

    // until healthcheck --endpoint '{url: "tcp://${RP_AMQP_HOST}:${RP_AMQP_PORT}"}' --endpoint '{url: "http://${RP_AMQP_HOST}:${RP_AMQP_APIPORT}/api/overview", basicAuthUsername: "${RP_AMQP_APIUSER}", basicAuthPassword: "${RP_AMQP_APIPASS}"}'; do sleep 1; done
    logging::info("Waiting for RabbitMQ");
    healthcheck::until(
        Duration::from_secs(180),
        &[
            r#"{url: "tcp://${RP_AMQP_HOST}:${RP_AMQP_PORT}"}"#,
            r#"{url: "http://${RP_AMQP_HOST}:${RP_AMQP_APIPORT}/api/overview", basicAuthUsername: "${RP_AMQP_APIUSER}", basicAuthPassword: "${RP_AMQP_APIPASS}"}"#,
        ],
    )?;
    logging::info("RabbitMQ is available");

    // exec '/bin/sh' -c 'exec java ${JAVA_OPTS} -jar "${APP_DIR}"/service-jobs-*exec.jar'
    logging::info("Starting ReportPortal Jobs");
    process::exec(
        "/bin/sh",
        [
            "-c",
            r#"exec java ${JAVA_OPTS} -jar "${APP_DIR}"/service-jobs-*exec.jar"#,
        ],
    )
}
