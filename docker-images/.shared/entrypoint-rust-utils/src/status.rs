use crate::files;
use anyhow::{Context, Result};

/// Status file read by the container healthcheck
pub const FILE: &str = "/homelab/tmpfs/status.txt";

/// Mark the container as still starting
pub fn starting() -> Result<()> {
    write_status("starting\n")
}

/// Mark the container as started
pub fn started() -> Result<()> {
    write_status("started\n")
}

fn write_status(status: &str) -> Result<()> {
    files::write_file_with_mode(FILE, status.as_bytes(), 0o644).with_context(|| format!("write status file {FILE}"))
}
