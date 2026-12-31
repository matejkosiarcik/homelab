use entrypoint_utils::prelude::*;
use entrypoint_utils::{config, logging, process, volume};
use std::fs;

mod utils;

const CONFIG_DIRECTORY: &str = "/config";
const DASHBOARDS_DIRECTORY: &str = "/config/dashboards";
const SCRIPTS_DIRECTORY: &str = "/config/scripts";
const MANAGED_SCRIPTS_DIRECTORY: &str = "/homelab/config/scripts";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        CONFIG_DIRECTORY,
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    // Check application configuration
    config::check_yaml("/homelab/config/configuration.yaml")?;
    config::check_directory("/homelab/config/dashboards", &["yaml", "yml"], |path| config::check_yaml(path))?;
    config::check_directory("/homelab/config/scripts", &["yaml", "yml"], |path| config::check_yaml(path))?;

    logging::info("Linking Home Assistant configuration");
    utils::link_regular_files("/homelab/config", CONFIG_DIRECTORY)?;

    if let Err(err) = fs::remove_dir_all(DASHBOARDS_DIRECTORY)
        && err.kind() != std::io::ErrorKind::NotFound
    {
        return Err(err).with_context(|| format!("remove {DASHBOARDS_DIRECTORY}"));
    }
    fs::create_dir_all(DASHBOARDS_DIRECTORY).with_context(|| format!("create {DASHBOARDS_DIRECTORY}"))?;
    utils::link_regular_files("/homelab/config/dashboards", DASHBOARDS_DIRECTORY)?;

    fs::create_dir_all(SCRIPTS_DIRECTORY).with_context(|| format!("create {SCRIPTS_DIRECTORY}"))?;
    utils::remove_managed_scripts(SCRIPTS_DIRECTORY, &format!("{MANAGED_SCRIPTS_DIRECTORY}/"))?;
    utils::link_regular_files(MANAGED_SCRIPTS_DIRECTORY, SCRIPTS_DIRECTORY)?;
    logging::info("Home Assistant configuration is ready");

    // The upstream /init must run as PID 1, so it replaces the entrypoint instead of running under a supervisor
    logging::info("Starting Home Assistant");
    process::exec_no_args("/init")
}
