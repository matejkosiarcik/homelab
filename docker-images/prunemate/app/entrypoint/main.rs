use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, logging, process, supervisor::Supervisor, volume};
use std::process::{Command, Stdio};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&[
        "/homelab/data",
        "/homelab/logs/app",
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
    ])?;

    volume::check_readonly_files(&[
        "/homelab/config.json",
        "/homelab/tls-certs/client/docker-sockguard/ca.pem",
        "/homelab/tls-certs/client/docker-sockguard/cert.pem",
        "/homelab/tls-certs/client/docker-sockguard/key.pem",
    ])?;

    // Require application authentication
    environment::check_multiple(["PRUNEMATE_API_KEY", "PRUNEMATE_AUTH_PASSWORD_HASH", "PRUNEMATE_SECRET"])?;

    // stunnel /homelab/stunnel.conf &
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_process(
        Command::new("stunnel")
            .arg("/homelab/stunnel.conf")
            .stdin(Stdio::null()),
    )?;

    // exec python3 /app/prunemate.py
    logging::info("Starting PruneMate");
    supervisor.start_main_forwarding(Command::new("python3").arg("/app/prunemate.py"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
