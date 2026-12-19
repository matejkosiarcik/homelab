use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec nginx-prometheus-exporter --nginx.scrape-uri='unix:/homelab/run/nginx-status-socket/status.sock:/stub_status'
    logging::info("Starting nginx Prometheus exporter");
    process::exec(
        "nginx-prometheus-exporter",
        ["--nginx.scrape-uri=unix:/homelab/run/nginx-status-socket/status.sock:/stub_status"],
    )
}
