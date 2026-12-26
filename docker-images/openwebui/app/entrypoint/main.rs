use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/data'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/data", "/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // mkdir -p '/app/backend/open_webui/static'
    // cp -R '/homelab/original/app/backend/open_webui/static/.' '/app/backend/open_webui/static'
    files::copy_directory_contents(
        "/homelab/original/app/backend/open_webui/static",
        "/app/backend/open_webui/static",
    )?;

    // exec bash '/app/backend/start.sh'
    logging::info("Starting Open WebUI");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("bash").args(["/app/backend/start.sh"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
