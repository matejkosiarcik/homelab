use entrypoint_utils::prelude::*;
use entrypoint_utils::{files, logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/default/logs'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/logs/default/logs", "/homelab/logs/healthcheck"])?;

    // mkdir -p '/app/.next/server/pages'
    // cp -R '/homelab/original/app/.next/server/pages/.' '/app/.next/server/pages'
    // mkdir -p '/app/config'
    // cp -R '/homelab/config/.' '/app/config'
    files::copy_directory_contents("/homelab/original/app/.next/server/pages", "/app/.next/server/pages")?;
    files::copy_directory_contents("/homelab/config", "/app/config")?;

    // exec '/usr/local/bin/docker-entrypoint.sh' node 'server.js'
    logging::info("Starting Crossroad");
    process::exec("/usr/local/bin/docker-entrypoint.sh", ["node", "server.js"])
}
