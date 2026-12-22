use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process, volume};
use std::time::Duration;

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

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
    process::exec("dozzle", ["agent"])
}
