use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{environment, logging, process, status, volume};
use std::process::Command;

const CRONTAB_FILE: &str = "/homelab/crontab.cron";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // cronfile='/homelab/crontab.cron'
    // Check that the crontab is a read-only regular file
    volume::check_readonly_file(CRONTAB_FILE)?;

    // printf 'starting\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    status::starting()?;

    // CRON='0'; export CRON
    // if [ "${HOMELAB_CRON_SKIP_INITIAL-}" != '1' ]; then sh '/homelab/cron-wrapper.sh'; fi
    if environment::get_or_default("HOMELAB_CRON_SKIP_INITIAL", "")? != "1" {
        logging::info("Running initial cron job");
        process::run_command_check_exit(Command::new("sh").arg("/homelab/cron-wrapper.sh").env("CRON", "0"))?;
    } else {
        logging::info("Skipping initial cron job");
    }

    // printf 'started\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    status::started()?;

    // CRON=1 exec supercronic "${cronfile}"
    logging::info("Starting supercronic");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("supercronic").arg(CRONTAB_FILE).env("CRON", "1"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
