use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    healthcheck, logging, process,
    signals::{self, ShutdownSignal, ShutdownSignals},
    wait::{self, Cancellation},
};
use std::{
    process::{Child, Command, Stdio},
    thread,
    time::{Duration, Instant},
};

const ENDPOINT: &str =
    r#"{url: "http:${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}/containers/json", timeout: "5s", noRedirect: true}"#;

pub(crate) fn run() -> Result<i32> {
    let mut signals = ShutdownSignals::new()?;

    // stunnel '/homelab/stunnel.conf' &
    let mut stunnel = process::spawn_command(
        Command::new("stunnel")
            .arg("/homelab/stunnel.conf")
            .stdin(Stdio::null()),
    )?;
    let cancellation = Cancellation::new();
    let mut exporter: Option<Child> = None;
    let mut shutdown_signal = ShutdownSignal::Terminate;
    let readiness_cancellation = cancellation.clone();

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}"; do sleep 1; done' sh '<Docker API endpoint>'
    logging::info("Checking Docker API availability");
    let readiness = thread::Builder::new()
        .name("Docker API readiness".into())
        .spawn(move || {
            let timeout = readiness_cancellation.timeout(Duration::from_secs(90));
            wait::until(&timeout, Duration::from_secs(1), |stop| healthcheck::check(stop, &[ENDPOINT]))
                .context("wait for Docker API")
        });

    let result = match readiness {
        Ok(readiness) => {
            let mut readiness = Some(readiness);
            let result = (|| -> Result<i32> {
                loop {
                    if let Some(signal) = signals.pending() {
                        shutdown_signal = signal;
                        return Ok(match signal {
                            ShutdownSignal::Interrupt => 130,
                            ShutdownSignal::Terminate => 143,
                        });
                    }
                    if let Some(status) = stunnel.try_wait().context("wait for stunnel")? {
                        bail!("stunnel exited with {status}");
                    }
                    if readiness.as_ref().is_some_and(|worker| worker.is_finished()) {
                        readiness
                            .take()
                            .unwrap()
                            .join()
                            .map_err(|_| std::io::Error::other("Docker API readiness thread panicked"))??;
                        logging::info("Docker API is available");

                        // exec node '/homelab/app/docker_stats_exporter.js'
                        logging::info("Starting Docker Stats exporter");
                        exporter = Some(process::spawn_command(
                            Command::new("node").arg("/homelab/app/docker_stats_exporter.js"),
                        )?);
                    }
                    if let Some(child) = &mut exporter {
                        if let Some(status) = child.try_wait().context("wait for Docker Stats exporter")? {
                            return Ok(process::status_code(status));
                        }
                    }
                    thread::sleep(Duration::from_millis(100));
                }
            })();
            cancellation.cancel();
            if let Some(readiness) = readiness {
                let _ = readiness.join();
            }
            result
        }
        Err(error) => Err(error).context("start Docker API readiness thread"),
    };

    for child in std::iter::once(&mut stunnel).chain(exporter.iter_mut()) {
        if let Err(error) = signals::signal_child(child, shutdown_signal) {
            logging::error(&format!("{error:#}"));
        }
    }
    let deadline = Instant::now() + Duration::from_secs(10);
    for child in std::iter::once(&mut stunnel).chain(exporter.iter_mut()) {
        loop {
            match child.try_wait() {
                Ok(Some(_)) => break,
                Ok(None) if Instant::now() < deadline => thread::sleep(Duration::from_millis(50)),
                _ => {
                    let _ = child.kill();
                    let _ = child.wait();
                    break;
                }
            }
        }
    }
    result
}
