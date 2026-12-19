use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process};

#[entrypoint]
fn main() -> Result<()> {
    // exec '/usr/bin/minio' server '/data' --address :9000 --console-address :9001
    logging::info("Starting MinIO Server");
    process::exec("/usr/bin/minio", ["server", "/data", "--address", ":9000", "--console-address", ":9001"])
}
