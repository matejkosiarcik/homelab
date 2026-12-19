use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/opt/bitnami/scripts/rabbitmq/entrypoint.sh' '/opt/bitnami/scripts/rabbitmq/run.sh'
    logging::info("Starting ReportPortal RabbitMQ");
    process::exec("/opt/bitnami/scripts/rabbitmq/entrypoint.sh", ["/opt/bitnami/scripts/rabbitmq/run.sh"])
}
