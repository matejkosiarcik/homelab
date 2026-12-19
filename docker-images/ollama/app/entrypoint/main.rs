use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};
use std::{fs, io::ErrorKind};

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/home/homelab/.ollama'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/home/homelab/.ollama", "/homelab/logs/healthcheck"])?;

    // rm -f '/home/homelab/.ollama/history'
    match fs::symlink_metadata("/home/homelab/.ollama/history") {
        Ok(metadata) if metadata.is_dir() => bail!("cannot remove directory /home/homelab/.ollama/history"),
        Ok(_) => fs::remove_file("/home/homelab/.ollama/history").context("remove /home/homelab/.ollama/history")?,
        Err(err) if err.kind() == ErrorKind::NotFound => {}
        Err(err) => return Err(err).context("inspect /home/homelab/.ollama/history"),
    }

    // exec ollama serve
    logging::info("Starting Ollama");
    process::exec("ollama", ["serve"])
}
