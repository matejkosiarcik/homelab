use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server/server.pem' --tlsCAFile '/homelab/certs/mongodb-server/ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client/ca.crt'
    logging::info("Starting MongoDB");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("docker-entrypoint.sh").args([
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
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
