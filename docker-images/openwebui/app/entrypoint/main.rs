use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/data", "/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    files::copy_directory_contents(
        "/homelab/original/app/backend/open_webui/static",
        "/app/backend/open_webui/static",
    )?;

    logging::info("Starting Open WebUI");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("bash").args(["/app/backend/start.sh"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
