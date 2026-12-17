use entrypoint_utils::prelude::*;
use entrypoint_utils::{files, logging, process};
use std::{env, fs, os::unix::process::CommandExt, process::Command};

#[entrypoint]
fn main() -> Result<()> {
    // printf 'starting\n' >'/homelab/tmpfs/status.txt'
    // chmod 0644 '/homelab/tmpfs/status.txt'
    files::write_file_with_mode("/homelab/tmpfs/status.txt", b"starting\n", 0o644)
        .context("write initial cron status")?;

    // CRON='0'; export CRON
    // if [ "${HOMELAB_CRON_SKIP_INITIAL-}" != '1' ]; then sh '/homelab/cron-wrapper.sh'; fi
    if env::var_os("HOMELAB_CRON_SKIP_INITIAL").is_none_or(|value| value != "1") {
        logging::info("Running initial cron job");
        let result =
            process::run_command(Command::new("/homelab/cron-wrapper.sh").env("CRON", "0"));
        if let Err(err) = &result {
            logging::error(&format!("{err:#}"));
            std::process::exit(process::exit_code(&result));
        }
    }

    // CRON=1
    // printf 'started\n' >'/homelab/tmpfs/status.txt'
    files::write_file_with_mode("/homelab/tmpfs/status.txt", b"started\n", 0o644)
        .context("write ready cron status")?;

    // cronfile='/homelab/crontab.cron'
    let cronfile = "/homelab/crontab.cron";

    // if [ ! -e "${cronfile}" ]; then exit 1; fi
    fs::metadata(cronfile).with_context(|| format!("Crontab file {cronfile} not found"))?;

    // exec supercronic "${cronfile}"
    logging::info("Starting supercronic");
    Err(Command::new("supercronic")
        .arg(cronfile)
        .env("CRON", "1")
        .exec())
    .context("execute supercronic")
}
