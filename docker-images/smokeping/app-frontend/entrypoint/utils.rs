use entrypoint_utils::prelude::*;
use entrypoint_utils::wait::Cancellation;
use std::{ffi::OsStr, fs, path::Path};

pub(crate) fn contains_rrd_file(directory: &Path, cancellation: &Cancellation) -> Result<bool> {
    if cancellation.is_cancelled() {
        bail!("RRD file scan cancelled");
    }
    if !fs::symlink_metadata(directory)
        .with_context(|| format!("inspect directory {}", directory.display()))?
        .is_dir()
    {
        return Ok(false);
    }
    for entry in fs::read_dir(directory).with_context(|| format!("read directory {}", directory.display()))? {
        if cancellation.is_cancelled() {
            bail!("RRD file scan cancelled");
        }
        let entry = entry.with_context(|| format!("read directory {}", directory.display()))?;
        let file_type = entry.file_type().context("inspect directory entry")?;
        if file_type.is_file() && entry.path().extension() == Some(OsStr::new("rrd")) {
            return Ok(true);
        }
        if file_type.is_dir() && contains_rrd_file(&entry.path(), cancellation)? {
            return Ok(true);
        }
    }
    Ok(false)
}
