use entrypoint_utils::prelude::*;
use entrypoint_utils::{endpoint, environment, healthcheck, logging, process, volume};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // until healthcheck --endpoint '{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}'; do sleep 1; done
    logging::info("Waiting for OpenSearch");
    healthcheck::until(
        Duration::from_secs(90),
        &[r#"{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}"#],
    )?;
    logging::info("OpenSearch is available");

    // AMQP_PROBE_ADDRESS="${AMQP_URL#*://}" with the scheme-specific default port
    let amqp_url = environment::get("AMQP_URL")?;
    let address = endpoint::tcp_address(&amqp_url, "amqps", "5672", "5671");

    // until healthcheck --endpoint '{url: "tcp://${AMQP_PROBE_ADDRESS}"}'; do sleep 1; done
    logging::info("Waiting for RabbitMQ");
    healthcheck::until_with_env(
        Duration::from_secs(180),
        &[r#"{url: "tcp://${AMQP_PROBE_ADDRESS}"}"#],
        &[("AMQP_PROBE_ADDRESS", &address)],
    )?;
    logging::info("RabbitMQ is available");

    // exec '/venv/bin/python' 'app/main.py'
    logging::info("Starting ReportPortal Analyzer");
    process::exec("/venv/bin/python", ["app/main.py"])
}
