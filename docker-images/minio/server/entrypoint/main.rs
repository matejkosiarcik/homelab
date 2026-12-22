use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/usr/bin/minio' server '/data' --address :9000 --console-address :9001
    logging::info("Starting MinIO Server");
    process::exec("/usr/bin/minio", ["server", "/data", "--address", ":9000", "--console-address", ":9001"])
}
