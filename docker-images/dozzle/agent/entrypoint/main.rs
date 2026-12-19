use entrypoint_utils::prelude::*;
use entrypoint_utils::{healthcheck, logging, process};
use std::time::Duration;

#[entrypoint]
fn main() -> Result<()> {
    // timeout 90 sh -c 'until healthcheck --endpoint ...; do sleep 1; done'
    logging::info("Checking Docker API availability");
    let endpoint = "{url: 'https://docker-sockguard:2375/containers/json', \
        tlsServerCACert: '/homelab/tls-certs/client/docker-sockguard/ca.pem', \
        tlsClientCert: '/homelab/tls-certs/client/docker-sockguard/cert.pem', \
        tlsClientKey: '/homelab/tls-certs/client/docker-sockguard/key.pem'}";
    healthcheck::until(Duration::from_secs(90), &[endpoint])
        .context("Docker API did not become available through SockGuard")?;
    logging::info("Docker API is available");

    // exec dozzle agent
    logging::info("Starting Dozzle Agent");
    process::exec("dozzle", ["agent"])
}
