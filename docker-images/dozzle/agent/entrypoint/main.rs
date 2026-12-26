use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::process::Command;
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // timeout 90 sh -c 'until healthcheck --endpoint ...; do sleep 1; done'
    logging::info("Checking Docker API availability");
    let endpoint = "{url: 'https://docker-sockguard:2375/containers/json', \
        tlsServerCACert: '/homelab/tls-certs/client/docker-sockguard/ca.pem', \
        tlsClientCert: '/homelab/tls-certs/client/docker-sockguard/cert.pem', \
        tlsClientKey: '/homelab/tls-certs/client/docker-sockguard/key.pem'}";
    healthcheck::until(Duration::from_secs(90), &[endpoint])?;
    logging::info("Docker API is available");

    // exec dozzle agent
    logging::info("Starting Dozzle Agent");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("dozzle").args(["agent"]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
