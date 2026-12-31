use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    config, files, logging, status,
    wait::{self, Cancellation},
};
use std::{fs, time::Duration};

pub(crate) const CONFIG_FILE: &str = "/config/config/system.xml";

// This setup waits for the config file after Jellyfin starts and enables the prometheus metrics endpoint
pub(crate) fn setup(cancellation: &Cancellation) -> Result<()> {
    let timeout = cancellation.timeout(Duration::from_secs(60));
    let result = wait::until(&timeout, Duration::from_secs(1), |_| {
        let content = fs::read(CONFIG_FILE).context("read Jellyfin config")?;
        ensure!(content.contains(&b'\n'), "Jellyfin config has no complete lines");
        Ok(())
    });
    if cancellation.is_cancelled() {
        return Ok(());
    }
    result.context("wait for Jellyfin config")?;
    logging::info("Config file found");

    if cancellation.wait(Duration::from_secs(10)) {
        return Ok(());
    }

    // Check the generated configuration before updating it
    config::check_xml(CONFIG_FILE)?;
    let content = fs::read_to_string(CONFIG_FILE).context("read Jellyfin config")?;
    let content = content.replace("<EnableMetrics>false</EnableMetrics>", "<EnableMetrics>true</EnableMetrics>");
    files::replace_file_atomic(CONFIG_FILE, content.as_bytes()).context("write Jellyfin config")?;
    ensure!(content.contains("<EnableMetrics>true</EnableMetrics>"), "failed to enable prometheus metrics");

    logging::info("Successfully enabled prometheus metrics");
    status::started()
}
