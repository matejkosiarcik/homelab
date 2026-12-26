use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    environment::check_multiple(["DOCKERSTATS_HOSTIP", "DOCKERSTATS_HOSTPORT"])?;
    process::exit_on_failure(utils::run()?)
}
