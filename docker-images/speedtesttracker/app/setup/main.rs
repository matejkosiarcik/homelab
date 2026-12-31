use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    httpcheck, logging, status,
    supervisor::{Supervisor, WorkerLifetime},
    volume,
    wait::{self, Cancellation},
};
use std::{env, time::Duration};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/setup"])?;
    status::starting()?;
    Supervisor::new(false)?
        .run_workers(|supervisor| supervisor.spawn_worker("Speedtest Tracker setup", WorkerLifetime::Finite, setup))
}

fn setup(stop: &Cancellation) -> Result<()> {
    logging::info("Starting Speedtest Tracker setup");
    // Check the token before waiting for Speedtest Tracker
    let token = env::var("SPEEDTEST_RUN_TOKEN").context("SPEEDTEST_RUN_TOKEN unset")?;
    ensure!(!token.is_empty(), "SPEEDTEST_RUN_TOKEN unset");

    // Wait for the local healthcheck, then give the application another second to settle
    logging::info("Waiting for Speedtest Tracker");
    let client = httpcheck::new_client(Duration::from_secs(2), true)?;
    let deadline = stop.timeout(Duration::from_secs(30));
    let readiness = wait::until(&deadline, Duration::from_secs(1), |_| {
        let request = client.get("https://127.0.0.1:443/api/healthcheck").build()?;
        httpcheck::check(&client, request)
    });
    if stop.is_cancelled() {
        return Ok(());
    }
    readiness.context("Speedtest Tracker did not become available")?;

    if stop.wait(Duration::from_secs(10)) {
        return Ok(());
    }

    // Trigger an initial speed test
    logging::info("Starting initial speed test");
    let client = httpcheck::new_client(Duration::from_secs(300), true)?;
    let request = client
        .post("https://127.0.0.1:443/api/v1/speedtests/run")
        .header("Accept", "application/json")
        .bearer_auth(token)
        .build()?;
    httpcheck::check(&client, request).context("start initial speed test")?;
    status::started()?;
    logging::info("Finished Speedtest Tracker setup");
    Ok(())
}
