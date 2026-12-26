use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{envsubst, files, logging, process, volume};
use std::process::Command;

const CONFIG: &str = "/homelab/tmpfs/config.txt";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // envsubst -no-digit -no-unset -no-empty -i '/homelab/config.txt' -o '/homelab/tmpfs/config.txt'
    envsubst::render_file("/homelab/config.txt", CONFIG)?;

    // cp '/homelab/rsa_key.pem' '/homelab/tmpfs/rsa_key.pem'
    // cp '/homelab/rsa_key.pem.pub' '/homelab/tmpfs/rsa_key.pem.pub'
    files::copy_file("/homelab/rsa_key.pem", "/homelab/tmpfs/rsa_key.pem")?;
    files::copy_file("/homelab/rsa_key.pem.pub", "/homelab/tmpfs/rsa_key.pem.pub")?;

    // exec wayvnc --config '/homelab/tmpfs/config.txt'
    logging::info("Starting WayVNC");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("wayvnc").args(["--config", CONFIG]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
