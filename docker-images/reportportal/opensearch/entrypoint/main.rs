use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{files, logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    files::copy_directory_contents("/homelab/original/usr/share/opensearch/config", "/usr/share/opensearch/config")?;

    logging::info("Starting ReportPortal OpenSearch");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("/usr/share/opensearch/opensearch-docker-entrypoint.sh").args(["opensearch"]),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
