use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    fswatch, logging,
    supervisor::{Supervisor, WorkerLifetime},
    volume,
};
use std::{
    sync::{Arc, mpsc},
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
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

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

    let mut supervisor = Supervisor::new(false)?;

    // sh '/homelab/main.sh'
    logging::info("Starting Kiwix");
    supervisor
        .spawn_worker("Kiwix server", WorkerLifetime::Continuous, move |stop| utils::run_server(receiver, stop))?;

    let watcher_to_close = Arc::clone(&watcher);
    supervisor.spawn_worker("ZIM watcher shutdown", WorkerLifetime::Continuous, move |stop| {
        while !stop.wait(Duration::from_secs(60)) {}
        watcher_to_close.close()
    })?;

    // inotifywait --monitor --recursive --event attrib,close_write,create,delete,modify,move --format '%w%f' '/homelab/data' | xargs -n1 sh '/homelab/main.sh' &
    supervisor.spawn_worker("ZIM file watcher", WorkerLifetime::Continuous, move |stop| {
        utils::watch_files(&watcher, updates, stop)
    })?;
    supervisor.run_forever()?;
    Ok(())
}
