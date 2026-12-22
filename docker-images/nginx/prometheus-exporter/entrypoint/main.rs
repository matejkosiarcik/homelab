use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec nginx-prometheus-exporter --nginx.scrape-uri='unix:/homelab/run/nginx-status-socket/status.sock:/stub_status'
    logging::info("Starting nginx Prometheus exporter");
    process::exec(
        "nginx-prometheus-exporter",
        ["--nginx.scrape-uri=unix:/homelab/run/nginx-status-socket/status.sock:/stub_status"],
    )
}
