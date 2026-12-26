use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{endpoint, environment, healthcheck, logging, process, thread, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    let mut threads = thread::Group::default();
    threads.launch("OpenSearch", || {
        logging::info("Waiting for OpenSearch");
        let endpoint =
            r#"{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}"#;
        healthcheck::until(Duration::from_secs(90), &[endpoint])?;
        logging::info("OpenSearch is available");
        Ok(())
    });
    threads.launch("RabbitMQ", || {
        logging::info("Waiting for RabbitMQ");
        let amqp_url = environment::get("AMQP_URL")?;
        let address = endpoint::tcp_address(&amqp_url, "amqps", "5672", "5671");
        healthcheck::until_with_env(
            Duration::from_secs(180),
            &[r#"{url: "tcp://${AMQP_PROBE_ADDRESS}"}"#],
            &[("AMQP_PROBE_ADDRESS", &address)],
        )?;
        logging::info("RabbitMQ is available");
        Ok(())
    });
    threads.join()?;

    // exec '/venv/bin/python' 'app/main.py'
    logging::info("Starting ReportPortal Analyzer");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/venv/bin/python").args(["app/main.py"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
