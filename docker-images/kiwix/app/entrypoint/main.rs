use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    fswatch, logging, process,
    signals::{self, ShutdownSignal, ShutdownSignals},
    volume,
};
use std::{
    process::{Child, Command, Stdio},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::Duration,
};

mod utils;

const MAIN_SCRIPT: &str = "/homelab/main.sh";
const DATA_DIRECTORY: &str = "/homelab/data";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/data'
    volume::check_readonly_directory(DATA_DIRECTORY)?;

    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // sh '/homelab/main.sh'
    logging::info("Starting Kiwix");
    process::run_check_exit("sh", [MAIN_SCRIPT])?;

    // inotifywait --monitor --recursive --event attrib,close_write,create,delete,modify,move --format '%w%f' '/homelab/data' | xargs -n1 sh '/homelab/main.sh' &
    let mut signals = ShutdownSignals::new()?;
    let watcher = Arc::new(fswatch::Watcher::new(
        DATA_DIRECTORY,
        fswatch::ATTRIBUTES
            | fswatch::CLOSE_WRITE
            | fswatch::CREATE
            | fswatch::DELETE
            | fswatch::MODIFY
            | fswatch::MOVE,
        true,
    )?);
    let (events_sender, events_receiver) = mpsc::sync_channel(256);
    let (watcher_done, watcher_result) = mpsc::channel();
    let stopping = Arc::new(AtomicBool::new(false));
    let watch_thread = {
        let watcher = Arc::clone(&watcher);
        let stopping = Arc::clone(&stopping);
        thread::spawn(move || {
            let result = watcher.watch(|path, _| {
                let mut path = path.to_path_buf();
                loop {
                    if stopping.load(Ordering::Relaxed) {
                        return Ok(());
                    }
                    match events_sender.try_send(path) {
                        Ok(()) => return Ok(()),
                        Err(mpsc::TrySendError::Full(queued_path)) => {
                            path = queued_path;
                            thread::sleep(Duration::from_millis(20));
                        }
                        Err(mpsc::TrySendError::Disconnected(_)) => bail!("ZIM file update worker stopped"),
                    }
                }
            });
            let _ = watcher_done.send(result);
        })
    };

    // exec sleep infinity
    let mut worker: Option<Child> = None;
    let mut worker_exit_code = None;
    let result = (|| -> Result<()> {
        loop {
            if signals.pending().is_some() {
                return Ok(());
            }
            match watcher_result.try_recv() {
                Ok(result) => {
                    result.context("watch ZIM files")?;
                    bail!("ZIM file watcher stopped");
                }
                Err(mpsc::TryRecvError::Disconnected) => bail!("ZIM file watcher thread stopped"),
                Err(mpsc::TryRecvError::Empty) => {}
            }
            if let Some(child) = &mut worker {
                if let Some(status) = child.try_wait().context("inspect ZIM file update worker")? {
                    if status.code().is_none() || status.code() == Some(255) {
                        logging::error(&format!("ZIM file update worker stopped: {status}"));
                        worker_exit_code = Some(if status.code().is_none() { 125 } else { 124 });
                        return Ok(());
                    }
                    if !status.success() {
                        logging::error(&format!("ZIM file update failed: {status}"));
                    }
                    worker = None;
                }
            }
            if worker.is_none() {
                if let Ok(path) = events_receiver.try_recv() {
                    worker = Some(process::spawn_command(
                        Command::new("sh").arg(MAIN_SCRIPT).arg(path).stdin(Stdio::null()),
                    )?);
                }
            }
            thread::sleep(Duration::from_millis(100));
        }
    })();

    stopping.store(true, Ordering::Relaxed);
    let _ = watcher.close();
    if let Some(child) = &mut worker {
        let _ = signals::signal_child(child, ShutdownSignal::Terminate);
        let _ = child.wait();
    }
    let _ = watch_thread.join();
    result?;
    if let Some(code) = worker_exit_code {
        process::exit_on_failure(code)?;
    }
    Ok(())
}
