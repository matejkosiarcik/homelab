use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    logging, process,
    signals::Termination,
    wait::{self, Cancellation},
    volume, files,
};
use std::{process::Stdio, thread, time::Duration};

mod utils;

pub(crate) const CERTIFICATE_DIRECTORY: &str = "/homelab/certs/letsencrypt";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/certs/letsencrypt'
    volume::check_readonly_directory(CERTIFICATE_DIRECTORY)?;

    // check_volume_directory 'rw' '/homelab/logs/apache'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/logs/apache", "/homelab/logs/healthcheck"])?;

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
    wait::exit_on_timeout(
        wait::until_exists(Duration::from_secs(90), "/homelab/certs/letsencrypt/fullchain.pem"),
        "Apache certificate did not become available",
    );

    // log INFO 'Certificates are available'
    // sleep 1
    logging::info("Certificates are available");
    thread::sleep(Duration::from_secs(1));

    let cancellation = Cancellation::new();
    utils::watch_certificates(cancellation.clone(), environment.clone());

    // trap 'apachectl -k stop; exit 0' TERM
    let termination = match Termination::new() {
        Ok(termination) => termination,
        Err(err) => {
            cancellation.cancel();
            return Err(err);
        }
    };

    // log INFO 'Starting Apache'
    // apachectl -D FOREGROUND &
    // wait "${apache_pid}"
    logging::info("Starting Apache");
    let code = process::start_command(&mut utils::apachectl(&["-D", "FOREGROUND"], &environment)).map(|(_, done)| {
        process::wait_or_cancel(&done, termination.cancellation()).unwrap_or_else(|| {
            if let Ok(mut child) =
                process::spawn_command(utils::apachectl(&["-k", "stop"], &environment).stdin(Stdio::null()))
            {
                let _ = child.wait();
            }
            0
        })
    });
    cancellation.cancel();
    process::exit_on_failure(code?)
}
