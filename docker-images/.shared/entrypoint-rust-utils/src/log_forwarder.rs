use crate::{logging, wait::Cancellation};
use anyhow::{Context, Result};
use std::{
    fs::{File, OpenOptions},
    io::{self, Write},
    os::unix::fs::{FileExt, MetadataExt},
    path::Path,
    time::Duration,
};

/// Follow a log by name, appending new bytes to the destination until cancelled
pub fn forward(
    source: impl AsRef<Path>,
    destination: impl AsRef<Path>,
    stop: &Cancellation,
) -> Result<()> {
    let source = source.as_ref();
    let destination = destination.as_ref();
    let mut current: Option<File> = None;
    let mut offset = 0;
    let mut buffer = [0; 65536];
    loop {
        let result = (|| -> Result<bool> {
            if current.is_none() {
                OpenOptions::new()
                    .create(true)
                    .append(true)
                    .open(destination)
                    .with_context(|| format!("open log destination {}", destination.display()))?;
                let file = File::open(source)
                    .with_context(|| format!("open log source {}", source.display()))?;
                offset = 0;
                current = Some(file);
            }
            let file = current.as_ref().unwrap();
            let metadata = file.metadata().context("inspect open log source")?;
            if metadata.len() < offset {
                offset = 0;
            }
            let count = file
                .read_at(&mut buffer, offset)
                .context("read log source")?;
            if count > 0 {
                let mut output = OpenOptions::new()
                    .create(true)
                    .append(true)
                    .open(destination)
                    .with_context(|| format!("open log destination {}", destination.display()))?;
                let mut remaining = &buffer[..count];
                while !remaining.is_empty() {
                    let written = output.write(remaining).context("write log destination")?;
                    if written == 0 {
                        return Err(io::Error::from(io::ErrorKind::WriteZero))
                            .context("write log destination");
                    }
                    offset += written as u64;
                    remaining = &remaining[written..];
                }
                return Ok(true);
            }
            match File::open(source) {
                Ok(next) => {
                    let next_metadata =
                        next.metadata().context("inspect replacement log source")?;
                    if metadata.dev() != next_metadata.dev()
                        || metadata.ino() != next_metadata.ino()
                    {
                        current = Some(next);
                        offset = 0;
                        return Ok(true);
                    }
                }
                Err(err) if err.kind() == io::ErrorKind::NotFound => {}
                Err(err) => {
                    return Err(err)
                        .with_context(|| format!("reopen log source {}", source.display()));
                }
            }
            Ok(false)
        })();
        match result {
            Ok(true) => continue,
            Ok(false) if stop.is_cancelled() => return Ok(()),
            Ok(false) => {
                stop.wait(Duration::from_millis(250));
            }
            Err(err) if stop.is_cancelled() => return Err(err),
            Err(err) => {
                logging::warn(&format!(
                    "Log forwarder for {}: {err:#}; retrying",
                    source.display()
                ));
                stop.wait(Duration::from_secs(1));
            }
        }
    }
}
