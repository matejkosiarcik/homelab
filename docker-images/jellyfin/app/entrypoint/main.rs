use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    files, logging, process,
    signals::ChildSignals,
    status, volume,
    wait::{self, Cancellation},
};
use std::{fs, process::Command, thread, time::Duration};

mod utils;

const CONFIG_FILE: &str = "/config/config/system.xml";

fn setup(cancellation: &Cancellation) -> Result<()> {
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

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;
    status::starting()?;

    let signals = ChildSignals::new()?;
    logging::info("Starting Jellyfin");
    let mut child = process::spawn_command(&mut Command::new("/jellyfin/jellyfin"))?;
    let cancellation = Cancellation::new();
    let child_cancellation = cancellation.clone();
    let child_thread = thread::spawn(move || {
        let result = signals.wait(&mut child);
        child_cancellation.cancel();
        if result.is_err() {
            let _ = child.kill();
            let _ = child.wait();
        }
        result
    });

    let setup_thread = thread::spawn(move || setup(&cancellation));
    match setup_thread.join() {
        Ok(Ok(())) => logging::info("Jellyfin setup completed successfully"),
        Ok(Err(error)) => logging::error(&format!("Jellyfin setup failed: {error:#}")),
        Err(_) => logging::error("Jellyfin setup thread panicked"),
    }

    let status = child_thread
        .join()
        .unwrap_or_else(|_| bail!("Jellyfin supervisor thread panicked"))?;
    process::exit_on_failure(process::status_code(status))
}
