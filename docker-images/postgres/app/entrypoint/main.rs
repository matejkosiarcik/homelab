use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec docker-entrypoint.sh postgres -c config_file='/homelab/postgresql.conf' -c hba_file='/homelab/pg_hba.conf'
    logging::info("Starting PostgreSQL");
    process::exec(
        "docker-entrypoint.sh",
        [
            "postgres",
            "-c",
            "config_file=/homelab/postgresql.conf",
            "-c",
            "hba_file=/homelab/pg_hba.conf",
        ],
    )
}
