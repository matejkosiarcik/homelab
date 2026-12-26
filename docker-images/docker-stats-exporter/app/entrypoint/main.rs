use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, supervisor::Supervisor, volume, wait};
use std::{
    process::{Command, Stdio},
    time::Duration,
};

const ENDPOINT: &str =
    r#"{url: "http://${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}/containers/json", timeout: "5s", noRedirect: true}"#;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    environment::check_multiple(["DOCKERSTATS_HOSTIP", "DOCKERSTATS_HOSTPORT"])?;
    let mut supervisor = Supervisor::new(false)?;

    let mut stunnel = Command::new("stunnel");
    stunnel.arg("/homelab/stunnel.conf").stdin(Stdio::null());
    supervisor.start_process(&mut stunnel)?;

    logging::info("Checking Docker API availability");
    if !supervisor.wait_for(|stop| {
        let timeout = stop.timeout(Duration::from_secs(90));
        wait::until(&timeout, Duration::from_secs(1), |stop| healthcheck::check(stop, &[ENDPOINT]))
            .context("wait for Docker API")
    })? {
        let code = supervisor.shutdown_code();
        drop(supervisor);
        return process::exit_on_failure(code);
    }
    logging::info("Docker API is available");

    logging::info("Starting Docker Stats exporter");
    supervisor.start_main(Command::new("node").arg("/homelab/app/docker_stats_exporter.js"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
