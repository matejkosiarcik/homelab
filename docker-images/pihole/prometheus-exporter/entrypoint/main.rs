use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, volume};
use std::time::Duration;

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // Test app availability before starting
    logging::info("Checking app availability");
    let protocol = environment::get("PIHOLE_PROTOCOL")?;
    let host = environment::get("PIHOLE_HOSTNAME")?;
    let port = environment::get("PIHOLE_PORT")?;
    let skip_tls = environment::get_or_default("SKIP_TLS_VERIFICATION", "false")?.to_ascii_lowercase();
    let insecure = ["1", "t", "true"].contains(&skip_tls.as_str());
    let endpoint = format!(
        r#"{{url: "{protocol}://{host}:{port}/api/info/login", timeout: "5s", noRedirect: true, insecure: {insecure}}}"#
    );
    healthcheck::until(Duration::from_secs(90), &[&endpoint])?;

    // log INFO 'App check successful'
    // exec pihole-exporter
    logging::info("App check successful");
    logging::info("Starting PiHole Prometheus exporter");
    process::exec_no_args("pihole-exporter")
}
