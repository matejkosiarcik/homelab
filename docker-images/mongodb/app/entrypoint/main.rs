use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server/server.pem' --tlsCAFile '/homelab/certs/mongodb-server/ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client/ca.crt'
    logging::info("Starting MongoDB");
    process::exec(
        "docker-entrypoint.sh",
        [
            "--auth",
            "--logpath",
            "/homelab/logs/default/mongodb.log",
            "--tlsMode",
            "requireTLS",
            "--tlsCertificateKeyFile",
            "/homelab/certs/mongodb-server/server.pem",
            "--tlsCAFile",
            "/homelab/certs/mongodb-server/ca.crt",
            "--tlsClusterCAFile",
            "/homelab/certs/mongodb-client/ca.crt",
        ],
    )
}
