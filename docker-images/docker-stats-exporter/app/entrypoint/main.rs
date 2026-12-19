use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, volume};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // stunnel '/homelab/stunnel.conf' &
    if let Err(err) = process::start("stunnel", ["/homelab/stunnel.conf"]) {
        logging::error(&format!("{err:#}"));
    }

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}"; do sleep 1; done' sh '<Docker API endpoint>'
    logging::info("Checking Docker API availability");
    let (host, port) = (environment::get("DOCKERSTATS_HOSTIP")?, environment::get("DOCKERSTATS_HOSTPORT")?);
    let endpoint = r#"{url: "http://${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}/containers/json", timeout: "5s", noRedirect: true}"#;
    if let Err(err) = healthcheck::until(Duration::from_secs(90), &[endpoint]) {
        logging::error(&format!("Timeout error: Docker API did not become available on {host}:{port}: {err:#}"));
        std::process::exit(124);
    }
    logging::info("Docker API is available");

    // exec node '/homelab/app/docker_stats_exporter.js'
    logging::info("Starting Docker Stats exporter");
    process::exec("node", ["/homelab/app/docker_stats_exporter.js"])
}
