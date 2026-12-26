use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;
use std::{fs, path::Path};

const SOCKET_DIRECTORY: &str = "/homelab/sock";
const LOG_FILE: &str = "/homelab/logs/default/unbound.log";
const CONFIG_FILE: &str = "/homelab/unbound.conf";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/sock'
    // check_volume_directory 'rw' '/homelab/logs/default'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[
        SOCKET_DIRECTORY,
        "/homelab/logs/default",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // ls -lah '/homelab/sock' >'/dev/null'
    for entry in fs::read_dir(SOCKET_DIRECTORY).with_context(|| format!("read {SOCKET_DIRECTORY}"))? {
        fs::symlink_metadata(entry?.path()).with_context(|| format!("inspect {SOCKET_DIRECTORY} entry"))?;
    }

    // touch '/homelab/sock/unbound.sock'
    files::touch_files(["/homelab/sock/unbound.sock"])?;

    // if [ ! -e '/homelab/logs/default/unbound.log' ]; then touch '/homelab/logs/default/unbound.log'; chmod 0644 '/homelab/logs/default/unbound.log'; fi
    if !Path::new(LOG_FILE)
        .try_exists()
        .with_context(|| format!("inspect {LOG_FILE}"))?
    {
        files::touch_files_with_mode([LOG_FILE], 0o644)?;
    }

    // unbound-checkconf '/homelab/unbound.conf'
    logging::info("Checking config");
    process::run_check_exit("unbound-checkconf", [CONFIG_FILE])?;
    logging::info("Config OK");

    // exec unbound -v -d -c '/homelab/unbound.conf'
    logging::info("Starting unbound");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("unbound").args(["-v", "-d", "-c", CONFIG_FILE]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
