use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/data'
    // check_volume_directory 'rw' '/homelab/cache'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/homelab/tmpfs'
    volume::check_writable_directories(&[
        "/homelab/data",
        "/homelab/cache",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        "/homelab/tmpfs",
    ])?;

    // mkdir -m 0700 '/homelab/tmpfs/dynamic'
    files::create_directory_with_mode("/homelab/tmpfs/dynamic", 0o700)?;

    // smokeping --check
    logging::info("Validating SmokePing configuration");
    process::run_check_exit("smokeping", ["--check"])?;
    logging::info("SmokePing configuration is valid");

    // exec smokeping --nodaemon --logfile=/dev/stderr
    logging::info("Starting SmokePing");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("smokeping").args(["--nodaemon", "--logfile=/dev/stderr"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
