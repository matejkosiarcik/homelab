use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    certificate, logging, process,
    signals::ChildSignal,
    supervisor::{MainShutdown, Supervisor, WorkerLifetime},
    volume,
    wait::{self, Cancellation},
};
use std::{
    process::{Command, Stdio},
    sync::Arc,
    time::Duration,
};

mod utils;

const CONFIG_PATH: &str = "/tmp/nginx/nginx.conf";
const CERT_DIR: &str = "/homelab/certs/letsencrypt";
const CERT_PATH: &str = "/homelab/certs/letsencrypt/fullchain.pem";
const KEY_PATH: &str = "/homelab/certs/letsencrypt/privkey.pem";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/certs/letsencrypt'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/homelab/run/nginx-status-socket'
    volume::check_readonly_directory(CERT_DIR)?;
    volume::check_writable_directories(&[
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        "/homelab/run/nginx-status-socket",
    ])?;

    utils::configure()?;

    // Wait for the certificate and key written by Certificator
    logging::info("Waiting for certificates before starting");
    let timeout = Cancellation::with_timeout(Duration::from_secs(90));
    let last_fingerprint = wait::exit_on_timeout(
        wait::until(&timeout, Duration::from_secs(1), |_| certificate::fingerprint(CERT_PATH, KEY_PATH)),
        "nginx certificate and key did not become available",
    );
    logging::info("Certificates are available");

    // nginx -t -c '/tmp/nginx/nginx.conf'
    logging::info("Validating nginx config");
    process::run("nginx", ["-t", "-c", CONFIG_PATH]).context("nginx config is not valid")?;
    logging::info("Nginx config valid");

    // nginx -c '/tmp/nginx/nginx.conf' -g 'daemon off;'
    logging::info("Starting nginx");
    let mut command = Command::new("nginx");
    command
        .args(["-c", CONFIG_PATH, "-g", "daemon off;"])
        .stdin(Stdio::inherit())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit());

    let mut supervisor = Supervisor::new(false)?;
    let control = supervisor.start_managed_main(&mut command, MainShutdown::Signal(ChildSignal::Quit))?;

    let (watcher, events, watcher_done, watcher_thread) = utils::start_certificate_watcher()?;
    let watcher_to_close = Arc::clone(&watcher);
    supervisor.spawn_worker("nginx watcher shutdown", WorkerLifetime::Continuous, move |stop| {
        while !stop.wait(Duration::from_secs(60)) {}
        watcher_to_close.close()
    })?;
    supervisor.spawn_worker("nginx certificate watcher", WorkerLifetime::Continuous, move |stop| {
        let result = utils::watch_certificates(&events, &watcher_done, &control, stop, last_fingerprint);
        let close = watcher.close();
        let joined = watcher_thread
            .join()
            .map_err(|_| std::io::Error::other("certificate watcher thread panicked"));
        result?;
        close?;
        joined?;
        Ok(())
    })?;

    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
