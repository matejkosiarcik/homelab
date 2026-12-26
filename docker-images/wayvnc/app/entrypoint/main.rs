use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{envsubst, files, logging, process, volume};
use std::process::Command;

const CONFIG: &str = "/homelab/tmpfs/config.txt";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    envsubst::render_file("/homelab/config.txt", CONFIG)?;

    files::copy_file("/homelab/rsa_key.pem", "/homelab/tmpfs/rsa_key.pem")?;
    files::copy_file("/homelab/rsa_key.pem.pub", "/homelab/tmpfs/rsa_key.pem.pub")?;

    logging::info("Starting WayVNC");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("wayvnc").args(["--config", CONFIG]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
