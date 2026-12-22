use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/opt/bitnami/scripts/rabbitmq/entrypoint.sh' '/opt/bitnami/scripts/rabbitmq/run.sh'
    logging::info("Starting ReportPortal RabbitMQ");
    process::exec("/opt/bitnami/scripts/rabbitmq/entrypoint.sh", ["/opt/bitnami/scripts/rabbitmq/run.sh"])
}
