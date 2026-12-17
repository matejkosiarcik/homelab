use anyhow::{bail, Result};
use reqwest::blocking::{Client, Request};
use std::{io, time::Duration};

pub fn new_client(timeout: Duration, skip_tls_verification: bool) -> Result<Client> {
    Ok(Client::builder()
        .timeout(timeout)
        .redirect(reqwest::redirect::Policy::none())
        .danger_accept_invalid_certs(skip_tls_verification)
        .build()?)
}

pub fn check(client: &Client, request: Request) -> Result<()> {
    let mut response = client.execute(request)?;
    if response.status().as_u16() >= 400 {
        bail!(
            "HTTP request returned status {}",
            response.status().as_u16()
        );
    }
    io::copy(&mut response, &mut io::sink())?;
    Ok(())
}
