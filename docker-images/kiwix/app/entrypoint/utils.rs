use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    fswatch, logging, process,
    signals::{self, ShutdownSignal},
    wait::Cancellation,
};
use std::{
    ffi::OsStr,
    fs,
    path::PathBuf,
    process::{Child, Command, Stdio},
    sync::mpsc::{self, Receiver, SyncSender, TrySendError},
    thread,
    time::{Duration, Instant, SystemTime},
};

use crate::{DATA_DIRECTORY, PLACEHOLDER};

const POLL_INTERVAL: Duration = Duration::from_millis(100);

#[derive(PartialEq, Eq)]
struct Archive {
    path: PathBuf,
    modified: SystemTime,
    size: u64,
}

fn archives(initial: bool, cancellation: &Cancellation) -> Result<Vec<Archive>> {
    logging::info("Checking valid ZIM files");
    let mut files = Vec::new();
    for entry in fs::read_dir(DATA_DIRECTORY).context("read ZIM directory")? {
        let entry = entry.context("read ZIM directory entry")?;
        if entry.path().extension() != Some(OsStr::new("zim")) || !entry.file_type()?.is_file() {
            continue;
        }
        files.push(entry.path());
    }
    files.sort();

    let mut valid = Vec::new();
    for path in files {
        if cancellation.is_cancelled() {
            break;
        }
        if !initial {
            let mut child = process::spawn_command(
                Command::new("zimcheck")
                    .arg("--checksum")
                    .arg(&path)
                    .stdin(Stdio::null())
                    .stdout(Stdio::null())
                    .stderr(Stdio::null()),
            )?;
            let status = loop {
                if cancellation.is_cancelled() {
                    let _ = child.kill();
                    let _ = child.wait();
                    return Ok(Vec::new());
                }
                if let Some(status) = child.try_wait().context("wait for zimcheck")? {
                    break status;
                }
                cancellation.wait(POLL_INTERVAL);
            };
            if !status.success() {
                continue;
            }
        }
        let metadata = match fs::metadata(&path) {
            Ok(metadata) => metadata,
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => continue,
            Err(error) => return Err(error).with_context(|| format!("inspect {}", path.display())),
        };
        valid.push(Archive {
            path,
            modified: metadata.modified().context("read ZIM modification time")?,
            size: metadata.len(),
        });
    }
    Ok(valid)
}

fn send_update(updates: &SyncSender<Vec<PathBuf>>, mut paths: Vec<PathBuf>, cancellation: &Cancellation) -> Result<()> {
    loop {
        if cancellation.is_cancelled() {
            return Ok(());
        }
        match updates.try_send(paths) {
            Ok(()) => return Ok(()),
            Err(TrySendError::Full(pending)) => {
                paths = pending;
                cancellation.wait(POLL_INTERVAL);
            }
            Err(TrySendError::Disconnected(_)) => bail!("Kiwix server thread stopped"),
        }
    }
}

pub(crate) fn watch_files(
    watcher: &fswatch::Watcher,
    updates: SyncSender<Vec<PathBuf>>,
    cancellation: &Cancellation,
) -> Result<()> {
    let mut previous = archives(true, cancellation)?;
    send_update(&updates, previous.iter().map(|archive| archive.path.clone()).collect(), cancellation)?;

    let result = watcher.watch(|_, _| {
        let current = archives(false, cancellation)?;
        if !cancellation.is_cancelled() && current != previous {
            send_update(&updates, current.iter().map(|archive| archive.path.clone()).collect(), cancellation)?;
            previous = current;
        }
        Ok(())
    });
    if cancellation.is_cancelled() {
        return Ok(());
    }
    result.context("watch ZIM files")?;
    bail!("ZIM file watcher stopped unexpectedly")
}

fn stop_server(child: &mut Child) -> Result<()> {
    signals::signal_child(child, ShutdownSignal::Terminate)?;
    let deadline = Instant::now() + Duration::from_secs(10);
    loop {
        if child.try_wait().context("wait for Kiwix server")?.is_some() {
            return Ok(());
        }
        if Instant::now() >= deadline {
            child.kill().context("kill unresponsive Kiwix server")?;
            child.wait().context("reap Kiwix server")?;
            return Ok(());
        }
        thread::sleep(POLL_INTERVAL);
    }
}

pub(crate) fn run_server(updates: Receiver<Vec<PathBuf>>, cancellation: &Cancellation) -> Result<()> {
    let mut server: Option<Child> = None;
    let result = (|| -> Result<()> {
        loop {
            if cancellation.is_cancelled() {
                return Ok(());
            }
            if let Some(child) = &mut server {
                if let Some(status) = child.try_wait().context("inspect Kiwix server")? {
                    bail!("Kiwix server exited with {status}");
                }
            }
            match updates.recv_timeout(POLL_INTERVAL) {
                Ok(mut paths) => {
                    if let Some(child) = &mut server {
                        logging::info("Restarting server");
                        stop_server(child)?;
                    } else {
                        logging::info("Starting server initially");
                    }
                    server = None;
                    if paths.is_empty() {
                        logging::warn("No ZIM files found, using placeholder");
                        paths.push(PLACEHOLDER.into());
                    }
                    server = Some(process::spawn_command(Command::new("kiwix-serve").arg("--port=8080").args(paths))?);
                }
                Err(mpsc::RecvTimeoutError::Timeout) => {}
                Err(mpsc::RecvTimeoutError::Disconnected) if cancellation.is_cancelled() => return Ok(()),
                Err(mpsc::RecvTimeoutError::Disconnected) => bail!("ZIM file watcher stopped unexpectedly"),
            }
        }
    })();
    if let Some(mut child) = server {
        stop_server(&mut child)?;
    }
    result
}
