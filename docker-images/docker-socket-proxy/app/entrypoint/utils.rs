use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, supervisor::Supervisor, wait};
use std::{
    process::{Command, Stdio},
    time::Duration,
};

use crate::{CONFIG, TIMEOUT_VARIABLE};

pub(crate) fn supervise(timeout: &str) -> Result<i32> {
    let mut supervisor = Supervisor::new()?;

    // '/docker-entrypoint.sh' &
    logging::info("Starting HAProxy");
    let mut haproxy = Command::new("/docker-entrypoint.sh");
    haproxy.env(TIMEOUT_VARIABLE, timeout).stdin(Stdio::null());
    supervisor.start_process(&mut haproxy)?;

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}"; do sleep 1; done' sh '{url: "http://127.0.0.1:2376/_ping", body: "OK"}'
    logging::info("Waiting for the Docker API");
    if !supervisor.wait_for(|stop| {
        let timeout = stop.timeout(Duration::from_secs(90));
        wait::until(&timeout, Duration::from_secs(1), |stop| {
            healthcheck::check(stop, &[r#"{url: "http://127.0.0.1:2376/_ping", body: "OK"}"#])
        })
        .context("wait for Docker API")
    })? {
        return Ok(supervisor.shutdown_code());
    }
    logging::info("Docker API is available");

    // stunnel "${config_out}" &
    logging::info("Starting stunnel");
    let mut stunnel = Command::new("stunnel");
    stunnel.arg(CONFIG).env(TIMEOUT_VARIABLE, timeout).stdin(Stdio::null());
    supervisor.start_process(&mut stunnel)?;

    // wait "${haproxy_pid}" "${stunnel_pid}"
    supervisor.run_forever()
}
