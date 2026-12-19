use entrypoint_utils::prelude::*;
use entrypoint_utils::{files, logging, process, volume};
use std::{fs, path::Path};

const SOCKET_FILE: &str = "/homelab/sock/unbound.sock";
const LOG_FILE: &str = "/homelab/logs/default/unbound.log";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/sock'
    // check_volume_directory 'rw' '/homelab/logs/default'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/sock", "/homelab/logs/default", "/homelab/logs/healthcheck"])?;

    // ls -lah '/homelab/sock' >'/dev/null'
    for entry in fs::read_dir("/homelab/sock").context("read /homelab/sock")? {
        fs::symlink_metadata(entry?.path()).context("inspect /homelab/sock entry")?;
    }

    // if [ ! -e '/homelab/sock/unbound.sock' ]; then touch '/homelab/sock/unbound.sock'; fi
    if !Path::new(SOCKET_FILE)
        .try_exists()
        .with_context(|| format!("inspect {SOCKET_FILE}"))?
    {
        files::touch_files([SOCKET_FILE])?;
    }

    // if [ ! -e '/homelab/logs/default/unbound.log' ]; then touch '/homelab/logs/default/unbound.log'; chmod 0644 '/homelab/logs/default/unbound.log'; fi
    if !Path::new(LOG_FILE)
        .try_exists()
        .with_context(|| format!("inspect {LOG_FILE}"))?
    {
        files::touch_files_with_mode([LOG_FILE], 0o644)?;
    }

    // unbound-checkconf '/homelab/unbound.conf'
    logging::info("Checking config");
    process::run_check_exit("unbound-checkconf", ["/homelab/unbound.conf"])?;
    logging::info("Config OK");

    // exec unbound -v -d -c '/homelab/unbound.conf'
    logging::info("Starting unbound");
    process::exec("unbound", ["-v", "-d", "-c", "/homelab/unbound.conf"])
}
