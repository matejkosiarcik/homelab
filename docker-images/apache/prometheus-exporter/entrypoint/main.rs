use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, healthcheck, logging, process, signals::Termination, volume};
use std::{env, process::Command, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // apache_host='apache'
    // if [ "${HOMELAB_CONTAINER_VARIANT-}" != '' ] && [ "${HOMELAB_CONTAINER_VARIANT}" != 'default' ]; then apache_host="${apache_host}-${HOMELAB_CONTAINER_VARIANT}"; fi
    let mut apache_host = String::from("apache");
    let variant = env::var("HOMELAB_CONTAINER_VARIANT").unwrap_or_default();
    if !variant.is_empty() && variant != "default" {
        apache_host = format!("{apache_host}-{variant}");
    }

    // APACHE_HOST="${apache_host}"
    // export APACHE_HOST
    let environment = [("APACHE_HOST", apache_host.as_str())];

    // log INFO 'Checking Apache status endpoint availability'
    logging::info("Checking Apache status endpoint availability");

    // if [ "${PROXY_PROMETHEUS_PASSWORD+x}" != 'x' ]; then
    //     log ERROR 'Could not read PROXY_PROMETHEUS_PASSWORD: environment variable is not set'
    //     exit 1
    // fi
    // endpoint='{url: "https://${APACHE_HOST}/.apache/status?auto", basicAuthUsername: "prometheus", basicAuthPassword: "${PROXY_PROMETHEUS_PASSWORD}", insecure: true, noRedirect: true}'
    // timeout 120s sh -c 'until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do sleep 1; done' sh "${endpoint}"
    let password = environment::get("PROXY_PROMETHEUS_PASSWORD")?;
    let endpoint = r#"{url: "https://${APACHE_HOST}/.apache/status?auto", basicAuthUsername: "prometheus", basicAuthPassword: "${PROXY_PROMETHEUS_PASSWORD}", insecure: true, noRedirect: true}"#;
    healthcheck::until_with_env(Duration::from_secs(120), &[endpoint], &environment)?;

    // log INFO 'Apache status endpoint is available'
    logging::info("Apache status endpoint is available");

    // trap 'exit 0' TERM
    let termination = Termination::new()?;

    // log INFO 'Starting Apache Prometheus exporter'
    // prometheus-apache-exporter --insecure --scrape_uri="https://prometheus:${PROXY_PROMETHEUS_PASSWORD}@${apache_host}/.apache/status?auto" &
    // wait "${program_pid}"
    logging::info("Starting Apache Prometheus exporter");
    let mut exporter = Command::new("prometheus-apache-exporter");
    exporter.args([
        "--insecure",
        &format!("--scrape_uri=https://prometheus:{password}@{apache_host}/.apache/status?auto"),
    ]);
    let (_, done) = process::start_command(process::set_env(&mut exporter, environment))?;
    let code = process::wait_or_cancel(&done, termination.cancellation()).unwrap_or(0);
    if code != 0 {
        std::process::exit(code);
    }
    Ok(())
}
