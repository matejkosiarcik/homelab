use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    healthcheck, logging, process,
    signals::{self, ShutdownSignal, ShutdownSignals},
};
use std::{
    process::{Child, Command, Stdio},
    thread,
    time::Duration,
};

pub(crate) const TIMEOUT_VARIABLE: &str = "STUNNEL_TIMEOUT_CLOSE";
pub(crate) const CONFIG: &str = "/homelab/tmpfs/stunnel.conf";

pub(crate) fn wait_for_children(
    haproxy: &mut Child,
    stunnel: &mut Child,
    signals: &mut ShutdownSignals,
) -> Result<i32> {
    // wait "${haproxy_pid}" "${stunnel_pid}"
    let mut haproxy_done = false;
    let mut stunnel_status = None;
    loop {
        if signals.pending().is_some() {
            return Ok(0);
        }
        if !haproxy_done {
            haproxy_done = haproxy.try_wait().context("wait for HAProxy")?.is_some();
        }
        if stunnel_status.is_none() {
            stunnel_status = stunnel.try_wait().context("wait for stunnel")?;
        }
        if let Some(status) = stunnel_status.filter(|_| haproxy_done) {
            return Ok(process::status_code(status));
        }
        thread::sleep(Duration::from_millis(100));
    }
}

pub(crate) fn supervise(timeout: &str) -> Result<i32> {
    // '/docker-entrypoint.sh' &
    // haproxy_pid="${!}"
    logging::info("Starting HAProxy");
    let mut haproxy = process::spawn_command(
        Command::new("/docker-entrypoint.sh")
            .env(TIMEOUT_VARIABLE, timeout)
            .stdin(Stdio::null()),
    )?;
    let mut stunnel = None;
    let mut shutdown = None;
    let result = (|| -> Result<i32> {
        // log INFO 'Waiting for the Docker API'
        // if ! timeout 90s sh -c '
        //     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        //         sleep 1
        //     done
        // ' sh '{url: "http://127.0.0.1:2376/_ping", body: "OK"}'; then
        //     log ERROR 'Docker API did not become available'
        //     stop_children
        //     exit 1
        // fi
        logging::info("Waiting for the Docker API");
        healthcheck::until(Duration::from_secs(90), &[r#"{url: "http://127.0.0.1:2376/_ping", body: "OK"}"#])?;
        logging::info("Docker API is available");

        // trap 'stop_children; exit 0' TERM INT
        let signals = shutdown.insert(ShutdownSignals::new()?);

        // stunnel "${config_out}" &
        // stunnel_pid="${!}"
        logging::info("Starting stunnel");
        let stunnel = stunnel.insert(process::spawn_command(
            Command::new("stunnel")
                .arg(CONFIG)
                .env(TIMEOUT_VARIABLE, timeout)
                .stdin(Stdio::null()),
        )?);
        wait_for_children(&mut haproxy, stunnel, signals)
    })();

    // kill -TERM "${child_pid}" 2>'/dev/null' || true
    // wait "${child_pid}" 2>'/dev/null' || true
    let _ = signals::signal_child(&mut haproxy, ShutdownSignal::Terminate);
    if let Some(stunnel) = &mut stunnel {
        let _ = signals::signal_child(stunnel, ShutdownSignal::Terminate);
    }
    let _ = haproxy.wait();
    if let Some(stunnel) = &mut stunnel {
        let _ = stunnel.wait();
    }
    result
}
