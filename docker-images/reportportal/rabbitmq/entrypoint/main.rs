use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec '/opt/bitnami/scripts/rabbitmq/entrypoint.sh' '/opt/bitnami/scripts/rabbitmq/run.sh'
    logging::info("Starting ReportPortal RabbitMQ");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("/opt/bitnami/scripts/rabbitmq/entrypoint.sh").args(["/opt/bitnami/scripts/rabbitmq/run.sh"]),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
