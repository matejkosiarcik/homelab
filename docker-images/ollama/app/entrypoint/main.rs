use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;
use std::{fs, io::ErrorKind};

const HISTORY_FILE: &str = "/home/homelab/.ollama/history";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        "/home/homelab/.ollama",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    match fs::symlink_metadata(HISTORY_FILE) {
        Ok(metadata) if metadata.is_dir() => bail!("cannot remove directory {HISTORY_FILE}"),
        Ok(_) => fs::remove_file(HISTORY_FILE).with_context(|| format!("remove {HISTORY_FILE}"))?,
        Err(err) if err.kind() == ErrorKind::NotFound => {}
        Err(err) => return Err(err).with_context(|| format!("inspect {HISTORY_FILE}")),
    }

    logging::info("Starting Ollama");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("ollama").args(["serve"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
