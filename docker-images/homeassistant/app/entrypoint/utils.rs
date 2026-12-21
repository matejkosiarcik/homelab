use entrypoint_utils::prelude::*;
use entrypoint_utils::{files, logging};
use std::{fs, os::unix::ffi::OsStrExt, path::Path};

pub(crate) fn link_regular_files(source: &str, destination: &str) -> Result<()> {
    if !fs::symlink_metadata(source)
        .with_context(|| format!("inspect {source}"))?
        .is_dir()
    {
        return Ok(());
    }
    for entry in fs::read_dir(source).with_context(|| format!("read directory {source}"))? {
        let entry = entry.with_context(|| format!("read directory {source}"))?;
        if !entry.file_type()?.is_file() {
            continue;
        }
        let name = entry.file_name();
        if let Err(err) = files::symlink_file(Path::new(source).join(&name), Path::new(destination).join(&name)) {
            logging::error(&format!("{err:#}"));
        }
    }
    Ok(())
}

pub(crate) fn remove_managed_scripts(directory: &str, target_prefix: &str) -> Result<()> {
    if !fs::symlink_metadata(directory)
        .with_context(|| format!("inspect {directory}"))?
        .is_dir()
    {
        return Ok(());
    }
    for entry in fs::read_dir(directory).with_context(|| format!("read directory {directory}"))? {
        let entry = entry.with_context(|| format!("read directory {directory}"))?;
        if !entry.file_type()?.is_symlink() {
            continue;
        }
        let path = entry.path();
        match fs::read_link(&path) {
            Ok(target) if target.as_os_str().as_bytes().starts_with(target_prefix.as_bytes()) => {
                if let Err(err) = fs::remove_file(&path) {
                    logging::error(&format!("remove {}: {err}", path.display()));
                }
            }
            Ok(_) => {}
            Err(err) => logging::error(&format!("read link {}: {err}", path.display())),
        }
    }
    Ok(())
}
