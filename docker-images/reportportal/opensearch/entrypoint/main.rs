use entrypoint_utils::prelude::*;
use entrypoint_utils::{files, logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // mkdir -p '/usr/share/opensearch/config'
    // cp -R '/homelab/original/usr/share/opensearch/config/.' '/usr/share/opensearch/config'
    files::copy_directory_contents("/homelab/original/usr/share/opensearch/config", "/usr/share/opensearch/config")?;

    // exec '/usr/share/opensearch/opensearch-docker-entrypoint.sh' opensearch
    logging::info("Starting ReportPortal OpenSearch");
    process::exec("/usr/share/opensearch/opensearch-docker-entrypoint.sh", ["opensearch"])
}
