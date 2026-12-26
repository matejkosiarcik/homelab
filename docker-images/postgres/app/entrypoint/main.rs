use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec docker-entrypoint.sh postgres -c config_file='/homelab/postgresql.conf' -c hba_file='/homelab/pg_hba.conf'
    logging::info("Starting PostgreSQL");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("docker-entrypoint.sh").args([
        "postgres",
        "-c",
        "config_file=/homelab/postgresql.conf",
        "-c",
        "hba_file=/homelab/pg_hba.conf",
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
