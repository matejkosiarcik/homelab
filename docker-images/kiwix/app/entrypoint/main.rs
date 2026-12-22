use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    fswatch, logging, process,
    signals::{self, ShutdownSignal, ShutdownSignals},
    volume,
};
use std::{
    io::Write,
    os::unix::ffi::OsStrExt,
    process::{Command, Stdio},
    sync::{Arc, mpsc},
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
    let mut worker = process::spawn_command(
        Command::new("xargs")
            .args(["-0", "-n1", "sh", MAIN_SCRIPT])
            .stdin(Stdio::piped()),
    )?;
    let mut writer = worker.stdin.take().context("open ZIM file update worker input")?;
    let (watcher_done, watcher_result) = mpsc::channel();
    let watch_thread = {
        let watcher = Arc::clone(&watcher);
        thread::spawn(move || {
            let result = watcher.watch(|path, _| {
                writer
                    .write_all(path.as_os_str().as_bytes())
                    .and_then(|()| writer.write_all(b"\0"))
                    .context("send file change to worker")
            });
            let _ = watcher_done.send(result);
        })
    };

    // exec sleep infinity
    let mut supervise = || -> Result<()> {
        loop {
            if signals.pending().is_some() {
                return Ok(());
            }
            if let Ok(result) = watcher_result.try_recv() {
                result.context("watch ZIM files")?;
                bail!("ZIM file watcher stopped");
            }
            if let Some(status) = worker.try_wait().context("inspect ZIM file update worker")? {
                if !status.success() {
                    logging::error(&format!("ZIM file update worker stopped: {status}"));
                    return process::exit_on_failure(process::status_code(status));
                }
                bail!("ZIM file update worker stopped");
            }
            thread::sleep(Duration::from_millis(100));
        }
    };
    let result = supervise();

    let _ = watcher.close();
    let _ = signals::signal_child(&mut worker, ShutdownSignal::Terminate);
    let _ = watch_thread.join();
    let _ = worker.wait();
    result
}
