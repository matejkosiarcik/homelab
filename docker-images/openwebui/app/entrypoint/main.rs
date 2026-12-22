use entrypoint_utils::prelude::*;
use entrypoint_utils::{files, logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/data'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/data", "/homelab/logs/healthcheck"])?;

    // mkdir -p '/app/backend/open_webui/static'
    // cp -R '/homelab/original/app/backend/open_webui/static/.' '/app/backend/open_webui/static'
    files::copy_directory_contents(
        "/homelab/original/app/backend/open_webui/static",
        "/app/backend/open_webui/static",
    )?;

    // exec bash '/app/backend/start.sh'
    logging::info("Starting Open WebUI");
    process::exec("bash", ["/app/backend/start.sh"])
}
