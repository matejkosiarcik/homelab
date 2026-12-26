use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, supervisor::Supervisor, volume};
use std::{process::Command, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    let mut apache_host = String::from("apache");
    let variant = environment::get_or_default("HOMELAB_CONTAINER_VARIANT", "default")?;
    if variant != "default" {
        apache_host = format!("{apache_host}-{variant}");
    }

    let environment = [("APACHE_HOST", apache_host.as_str())];

    logging::info("Checking Apache status endpoint availability");

    let password = environment::get("PROXY_PROMETHEUS_PASSWORD")?;
    let endpoint = r#"{url: "https://${APACHE_HOST}/.apache/status?auto", basicAuthUsername: "prometheus", basicAuthPassword: "${PROXY_PROMETHEUS_PASSWORD}", insecure: true, noRedirect: true}"#;
    healthcheck::until_with_env(Duration::from_secs(120), &[endpoint], &environment)?;

    logging::info("Apache status endpoint is available");

    logging::info("Starting Apache Prometheus exporter");
    let mut exporter = Command::new("prometheus-apache-exporter");
    exporter.args([
        "--insecure",
        &format!("--scrape_uri=https://prometheus:{password}@{apache_host}/.apache/status?auto"),
    ]);
    exporter.stdin(std::process::Stdio::null());
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main(process::set_env(&mut exporter, environment))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
