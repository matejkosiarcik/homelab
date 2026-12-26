use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};
use std::fs;

mod utils;

const CONFIG_DIRECTORY: &str = "/config";
const DASHBOARDS_DIRECTORY: &str = "/config/dashboards";
const SCRIPTS_DIRECTORY: &str = "/config/scripts";
const MANAGED_SCRIPTS_DIRECTORY: &str = "/homelab/config/scripts";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/config'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[
        CONFIG_DIRECTORY,
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // find '/homelab/config' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/$(basename "${1}")" "/config/$(basename "${1}")"' - {} \;
    utils::link_regular_files("/homelab/config", CONFIG_DIRECTORY)?;

    // rm -rf '/config/dashboards'
    // mkdir -p '/config/dashboards'
    // find '/homelab/config/dashboards' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/dashboards/$(basename "${1}")" "/config/dashboards/$(basename "${1}")"' - {} \;
    if let Err(err) = fs::remove_dir_all(DASHBOARDS_DIRECTORY)
        && err.kind() != std::io::ErrorKind::NotFound
    {
        return Err(err).with_context(|| format!("remove {DASHBOARDS_DIRECTORY}"));
    }
    fs::create_dir_all(DASHBOARDS_DIRECTORY).with_context(|| format!("create {DASHBOARDS_DIRECTORY}"))?;
    utils::link_regular_files("/homelab/config/dashboards", DASHBOARDS_DIRECTORY)?;

    // mkdir -p '/config/scripts'
    // find '/config/scripts' -type l -mindepth 1 -maxdepth 1 -exec sh -c 'case "$(readlink "${1}")" in "/homelab/config/scripts/"*) rm -f "${1}" ;; esac' - {} \;
    // find '/homelab/config/scripts' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/scripts/$(basename "${1}")" "/config/scripts/$(basename "${1}")"' - {} \;
    fs::create_dir_all(SCRIPTS_DIRECTORY).with_context(|| format!("create {SCRIPTS_DIRECTORY}"))?;
    utils::remove_managed_scripts(SCRIPTS_DIRECTORY, &format!("{MANAGED_SCRIPTS_DIRECTORY}/"))?;
    utils::link_regular_files(MANAGED_SCRIPTS_DIRECTORY, SCRIPTS_DIRECTORY)?;

    // The upstream /init must run as PID 1, so it replaces the entrypoint instead of running under a supervisor
    // exec '/init'
    logging::info("Starting Home Assistant");
    process::exec_no_args("/init")
}
