use entrypoint_utils::prelude::*;
use entrypoint_utils::{files, logging, process, volume};
use std::{env, process::Command};

const STATUS_FILE: &str = "/homelab/tmpfs/status.txt";
const CRONTAB_FILE: &str = "/homelab/crontab.cron";

#[entrypoint]
fn main() -> Result<()> {
    // cronfile='/homelab/crontab.cron'
    // Check that the crontab is a read-only regular file
    volume::check_readonly_file(CRONTAB_FILE)?;

    // CRON='0'; export CRON
    // if [ "${HOMELAB_CRON_SKIP_INITIAL-}" != '1' ]; then sh '/homelab/cron-wrapper.sh'; fi
    if env::var_os("HOMELAB_CRON_SKIP_INITIAL").is_none_or(|value| value != "1") {
        logging::info("Running initial cron job");
        let result = process::run_command(Command::new("sh").arg("/homelab/cron-wrapper.sh").env("CRON", "0"));
        if let Err(err) = &result {
            logging::error(&format!("{err:#}"));
            std::process::exit(process::exit_code(&result));
        }
    }

    // printf 'started\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    files::write_file_with_mode(STATUS_FILE, b"started\n", 0o644).context("write ready cron status")?;

    // CRON=1 exec supercronic "${cronfile}"
    logging::info("Starting supercronic");
    process::exec_command(Command::new("supercronic").arg(CRONTAB_FILE).env("CRON", "1"))
}
