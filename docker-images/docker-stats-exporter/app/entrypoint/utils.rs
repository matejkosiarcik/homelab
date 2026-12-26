use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, supervisor::Supervisor, wait};
use std::{
    process::{Command, Stdio},
    time::Duration,
};

const ENDPOINT: &str =
    r#"{url: "http:${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}/containers/json", timeout: "5s", noRedirect: true}"#;

pub(crate) fn run() -> Result<i32> {
    let mut supervisor = Supervisor::new()?;

    // stunnel '/homelab/stunnel.conf' &
    let mut stunnel = Command::new("stunnel");
    stunnel.arg("/homelab/stunnel.conf").stdin(Stdio::null());
    supervisor.start_process(&mut stunnel)?;

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}"; do sleep 1; done' sh '<Docker API endpoint>'
    logging::info("Checking Docker API availability");
    if !supervisor.wait_for(|stop| {
        let timeout = stop.timeout(Duration::from_secs(90));
        wait::until(&timeout, Duration::from_secs(1), |stop| healthcheck::check(stop, &[ENDPOINT]))
            .context("wait for Docker API")
    })? {
        return Ok(supervisor.shutdown_code());
    }
    logging::info("Docker API is available");

    // exec node '/homelab/app/docker_stats_exporter.js'
    logging::info("Starting Docker Stats exporter");
    supervisor.start_main(Command::new("node").arg("/homelab/app/docker_stats_exporter.js"))?;
    supervisor.run_forever()
}
