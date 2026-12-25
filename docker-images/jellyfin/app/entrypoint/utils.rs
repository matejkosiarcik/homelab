use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    files, logging, status,
    wait::{self, Cancellation},
};
use std::{fs, time::Duration};

const CONFIG_FILE: &str = "/config/config/system.xml";

/**
 * This setup runs after jellyfin starts
 * It waits for the config file to be present and then edits it
 * - enables prometheus metrics endpoint
 */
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

    let content = fs::read_to_string(CONFIG_FILE).context("read Jellyfin config")?;
    let content = content.replace("<EnableMetrics>false</EnableMetrics>", "<EnableMetrics>true</EnableMetrics>");
    files::replace_file_atomic(CONFIG_FILE, content.as_bytes()).context("write Jellyfin config")?;
    ensure!(content.contains("<EnableMetrics>true</EnableMetrics>"), "failed to enable prometheus metrics");

    logging::info("Successfully enabled prometheus metrics");
    status::started()
}
