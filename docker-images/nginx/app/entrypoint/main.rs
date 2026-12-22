use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    certificate, logging, process,
    signals::{self, ChildSignal, ShutdownSignals},
    volume,
    wait::{self, Cancellation},
};
use std::{
    process::{Command, ExitStatus, Stdio},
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
    volume::check_writable_directories(&["/homelab/logs/healthcheck", "/homelab/run/nginx-status-socket"])?;

    utils::configure()?;

    // Wait for the certificate and key written by Certificator
    logging::info("Waiting for certificates before starting");
    let timeout = Cancellation::with_timeout(Duration::from_secs(90));
    wait::exit_on_timeout(
        wait::until(&timeout, Duration::from_secs(1), |_| certificate::certificate_fingerprint().map(|_| ())),
        "nginx certificate and key did not become available",
    );
    let last_fingerprint = certificate::certificate_fingerprint()?;
    logging::info("Certificates are available");

    // nginx -t -c '/tmp/nginx/nginx.conf'
    logging::info("Validating nginx config");
    process::run("nginx", ["-t", "-c", CONFIG_PATH]).context("nginx config is not valid")?;
    logging::info("Nginx config valid");

    let (watcher, events, watcher_done, watcher_thread) = utils::start_certificate_watcher()?;
    let mut signals = ShutdownSignals::new()?;

    // nginx -c '/tmp/nginx/nginx.conf' -g 'daemon off;'
    logging::info("Starting nginx");
    let mut child = process::spawn_command(
        Command::new("nginx")
            .args(["-c", CONFIG_PATH, "-g", "daemon off;"])
            .stdin(Stdio::inherit())
            .stdout(Stdio::inherit())
            .stderr(Stdio::inherit()),
    )?;

    let result = utils::supervise(&mut child, &events, &watcher_done, &mut signals, last_fingerprint);
    if child
        .try_wait()
        .context("inspect nginx process during shutdown")?
        .is_none()
    {
        let _ = signals::send_signal(&child, ChildSignal::Quit);
    }
    let status: ExitStatus = child.wait().context("wait for nginx")?;
    let close_result = watcher.close();
    let thread_result = watcher_thread.join();
    close_result?;
    thread_result.map_err(|_| std::io::Error::other("certificate watcher thread panicked"))?;
    result?;
    process::exit_on_failure(process::status_code(status))
}
