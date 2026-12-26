use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    certificate, files, fswatch, logging, process,
    supervisor::{MainShutdown, Supervisor, WorkerLifetime},
    volume,
    wait::{self, Cancellation},
};
use std::{process::Stdio, sync::Arc, thread, time::Duration};

mod utils;

const CERTIFICATE_DIRECTORY: &str = "/homelab/certs/letsencrypt";
const CERTIFICATE_PATH: &str = "/homelab/certs/letsencrypt/fullchain.pem";
const KEY_PATH: &str = "/homelab/certs/letsencrypt/privkey.pem";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/certs/letsencrypt'
    volume::check_readonly_directory(CERTIFICATE_DIRECTORY)?;

    // check_volume_directory 'rw' '/homelab/logs/apache'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[
        "/homelab/logs/apache",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // find '/homelab/users' -type f
    // check_volume_file 'ro' for each user file
    volume::check_readonly_files_recursive("/homelab/users")?;

    // mkdir -p '/homelab/logs/apache'
    // touch '/homelab/logs/apache/generic-access.log' '/homelab/logs/apache/generic-error.log' '/homelab/logs/apache/http-access.log' '/homelab/logs/apache/http-error.log' '/homelab/logs/apache/https-access.log' '/homelab/logs/apache/https-error.log'
    files::touch_files([
        "/homelab/logs/apache/generic-access.log",
        "/homelab/logs/apache/generic-error.log",
        "/homelab/logs/apache/http-access.log",
        "/homelab/logs/apache/http-error.log",
        "/homelab/logs/apache/https-access.log",
        "/homelab/logs/apache/https-error.log",
    ])?;

    let environment = utils::configure_environment()?;

    // log INFO 'Waiting for certificates before starting'
    // timeout 90s sh -c 'until [ -e "/homelab/certs/letsencrypt/fullchain.pem" ]; do sleep 1; done'
    logging::info("Waiting for certificates before starting");
    let timeout = Cancellation::with_timeout(Duration::from_secs(90));
    let fingerprint = wait::exit_on_timeout(
        wait::until(&timeout, Duration::from_secs(1), |_| certificate::fingerprint(CERTIFICATE_PATH, KEY_PATH)),
        "Apache certificate and key did not become available",
    );

    // log INFO 'Certificates are available'
    // sleep 1
    logging::info("Certificates are available");
    thread::sleep(Duration::from_secs(1));

    // trap 'apachectl -k stop; exit 0' TERM
    let mut stop_command = utils::apachectl(&["-k", "stop"], &environment);
    stop_command.stdin(Stdio::null());

    // log INFO 'Starting Apache'
    // apachectl -D FOREGROUND &
    // wait "${apache_pid}"
    logging::info("Starting Apache");
    let mut command = utils::apachectl(&["-D", "FOREGROUND"], &environment);
    command.stdin(Stdio::null());
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_managed_main(&mut command, MainShutdown::Command(stop_command))?;

    let watcher = Arc::new(fswatch::Watcher::new(
        CERTIFICATE_DIRECTORY,
        fswatch::MODIFY | fswatch::CLOSE_WRITE | fswatch::CREATE | fswatch::MOVE,
        false,
    )?);
    let watcher_to_close = Arc::clone(&watcher);
    supervisor.spawn_worker("Apache watcher shutdown", WorkerLifetime::Continuous, move |stop| {
        while !stop.wait(Duration::from_secs(60)) {}
        watcher_to_close.close()
    })?;
    supervisor.spawn_worker("Apache certificate watcher", WorkerLifetime::Continuous, move |stop| {
        utils::watch_certificates(&watcher, stop, environment, fingerprint)
    })?;

    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
