use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, status, supervisor::Supervisor, volume};

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // printf 'starting\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    status::starting()?;

    // sh '/homelab/setup.sh'
    logging::info("Starting script setup");
    process::run_check_exit("sh", ["/homelab/setup.sh"])?;
    logging::info("Finished setup");

    // printf 'started\n' >'/homelab/tmpfs/status.txt'
    status::started()?;

    // exec sleep infinity
    let mut supervisor = Supervisor::new(false)?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
