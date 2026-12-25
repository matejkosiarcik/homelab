use entrypoint_utils::prelude::*;
use entrypoint_utils::{fswatch, logging, signals::ShutdownSignals, volume, wait::Cancellation};
use std::{
    sync::{Arc, mpsc},
    thread,
    time::Duration,
};

mod utils;

const DATA_DIRECTORY: &str = "/homelab/data";
const PLACEHOLDER: &str = "/homelab/default-data/empty.zim";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/data'
    volume::check_readonly_directory(DATA_DIRECTORY)?;

    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    let mut signals = ShutdownSignals::new()?;
    let cancellation = Cancellation::new();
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
    let (updates, receiver) = mpsc::sync_channel(1);

    // sh '/homelab/main.sh'
    logging::info("Starting Kiwix");
    let server_cancellation = cancellation.clone();
    let server = thread::Builder::new()
        .name("Kiwix server".into())
        .spawn(move || utils::run_server(receiver, &server_cancellation))
        .context("start Kiwix server thread")?;

    // inotifywait --monitor --recursive --event attrib,close_write,create,delete,modify,move --format '%w%f' '/homelab/data' | xargs -n1 sh '/homelab/main.sh' &
    let watcher_cancellation = cancellation.clone();
    let file_watcher = Arc::clone(&watcher);
    let watcher_thread = thread::Builder::new()
        .name("ZIM file watcher".into())
        .spawn(move || utils::watch_files(&file_watcher, updates, &watcher_cancellation));

    let result = match watcher_thread {
        Ok(watcher_thread) => {
            // exec sleep infinity
            while !server.is_finished() && !watcher_thread.is_finished() {
                if signals.pending().is_some() {
                    break;
                }
                thread::sleep(Duration::from_millis(100));
            }

            cancellation.cancel();
            let close = watcher.close();
            let watch_result = watcher_thread
                .join()
                .map_err(|_| std::io::Error::other("ZIM file watcher thread panicked"));
            let server_result = server
                .join()
                .map_err(|_| std::io::Error::other("Kiwix server thread panicked"));
            close?;
            watch_result??;
            server_result?
        }
        Err(error) => {
            cancellation.cancel();
            let _ = server.join();
            Err(error).context("start ZIM file watcher thread")
        }
    };
    result
}
