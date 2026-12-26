use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, status, supervisor::Supervisor, volume};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    status::starting()?;

    logging::info("Starting script setup");
    process::run_check_exit("sh", ["/homelab/setup.sh"])?;
    logging::info("Finished setup");

    status::started()?;

    let mut supervisor = Supervisor::new(false)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
