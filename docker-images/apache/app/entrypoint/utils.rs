use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    base64, certificate, environment, fswatch, logging, process,
    wait::{self, Cancellation},
};
use std::{
    process::{Command, Stdio},
    sync::Arc,
    thread,
    time::Duration,
};

use crate::{CERTIFICATE_DIRECTORY, CERTIFICATE_PATH, KEY_PATH};

pub(crate) fn configure_environment() -> Result<Vec<(&'static str, String)>> {
    // if [ "${HOMELAB_ENV-x}" = 'x' ]; then
    // if [ "${HOMELAB_APP_TYPE-x}" = 'x' ]; then
    // if [ "${HOMELAB_APP_EXTERNAL_DOMAIN-x}" = 'x' ]; then
    let homelab_env = environment::get("HOMELAB_ENV")?;
    let app_type = environment::get("HOMELAB_APP_TYPE")?;
    let mut host = environment::get("HOMELAB_APP_EXTERNAL_DOMAIN")?;
    if ["prometheus", "smtp4dev", "vnc"].contains(&app_type.as_str()) {
        let encoded = environment::get("HOMELAB_UPSTREAM_BASIC_AUTH")?.replace(['\r', '\n'], "");
        let valid = base64::decode(encoded)
            .is_ok_and(|decoded| decoded.starts_with(b"admin:") && decoded.len() > b"admin:".len());
        if !valid {
            bail!("invalid HOMELAB_UPSTREAM_BASIC_AUTH");
        }
    }

    // if [ "${HOMELAB_ENV}" = 'prod' ]; then PROXY_HTTP_PORT='80'; PROXY_HTTPS_PORT='443'
    // elif [ "${HOMELAB_ENV}" = 'dev' ]; then PROXY_HTTP_PORT='8080'; PROXY_HTTPS_PORT='8443'
    let (http_port, https_port) = match homelab_env.as_str() {
        "prod" => ("80", "443"),
        "dev" => ("8080", "8443"),
        _ => bail!("Unknown HOMELAB_ENV: {homelab_env} for HOMELAB_APP_TYPE: {app_type}"),
    };

    // if [ "${PROXY_HTTPS_PORT}" = '443' ]; then PROXY_EXTERNAL_HOST="${HOMELAB_APP_EXTERNAL_DOMAIN}"
    // else PROXY_EXTERNAL_HOST="${HOMELAB_APP_EXTERNAL_DOMAIN}:${PROXY_HTTPS_PORT}"
    if https_port != "443" {
        host.push_str(&format!(":{https_port}"));
    }

    // if [ "${HOMELAB_FORCE_PROTOCOL-}" = 'HTTP' ]; then PROXY_FORCE_HTTPS='false'
    // else PROXY_FORCE_HTTPS='true'
    // if [ "${HOMELAB_FORCE_PROTOCOL-}" = 'HTTP' ]; then PROXY_REDIRECT_TO_HTTP_OR_HTTPS='HTTP'
    // else PROXY_REDIRECT_TO_HTTP_OR_HTTPS='HTTPS'
    let (force_https, redirect) = if environment::get_or_default("HOMELAB_FORCE_PROTOCOL", "")? == "HTTP" {
        ("false", "HTTP")
    } else {
        ("true", "HTTPS")
    };

    // export datetime_format PROXY_HTTP_PORT PROXY_HTTPS_PORT PROXY_EXTERNAL_HOST PROXY_FORCE_HTTPS PROXY_REDIRECT_TO_HTTP_OR_HTTPS
    // PROXY_PROMETHEUS_EXPORTER_URL='http://apache-prometheus-exporter:9117'
    // export PROXY_PROMETHEUS_EXPORTER_URL
    Ok(vec![
        ("datetime_format", "+%Y-%m-%dT%H:%M:%S.%3NZ".into()),
        ("PROXY_HTTP_PORT", http_port.into()),
        ("PROXY_HTTPS_PORT", https_port.into()),
        ("PROXY_EXTERNAL_HOST", host),
        ("PROXY_FORCE_HTTPS", force_https.into()),
        ("PROXY_REDIRECT_TO_HTTP_OR_HTTPS", redirect.into()),
        ("PROXY_PROMETHEUS_EXPORTER_URL", "http://apache-prometheus-exporter:9117".into()),
    ])
}

pub(crate) fn apachectl(args: &[&str], environment: &[(&str, String)]) -> Command {
    let mut command = Command::new("apachectl");
    process::set_env(&mut command, environment.iter().map(|(name, value)| (*name, value)));
    command.args(args);
    command
}

pub(crate) fn watch_certificates(
    cancellation: Cancellation,
    environment: Vec<(&'static str, String)>,
    mut last_fingerprint: Vec<u8>,
) {
    // inotifywait --monitor --event modify --format '%w%f' --include 'fullchain\.pem' '/homelab/certs/letsencrypt' | while IFS= read -r _; do
    //     sleep 1
    //     log INFO 'Detected new certificates - Restarting apache'
    //     apachectl -k restart
    // done &
    let watcher = match fswatch::Watcher::new(
        CERTIFICATE_DIRECTORY,
        fswatch::MODIFY | fswatch::CLOSE_WRITE | fswatch::CREATE | fswatch::MOVE,
        false,
    ) {
        Ok(watcher) => Arc::new(watcher),
        Err(err) => {
            logging::error(&format!("{err:#}"));
            return;
        }
    };
    let closer = Arc::clone(&watcher);
    let close_cancel = cancellation.clone();
    thread::spawn(move || {
        while !close_cancel.wait(Duration::from_secs(60)) {}
        let _ = closer.close();
    });
    thread::spawn(move || {
        let mut check = || -> Result<()> {
            if cancellation.wait(Duration::from_secs(1)) {
                return Ok(());
            }
            loop {
                let fingerprint = match wait::until(&cancellation, Duration::from_secs(5), |_| {
                    certificate::fingerprint(CERTIFICATE_PATH, KEY_PATH)
                }) {
                    Ok(fingerprint) => fingerprint,
                    Err(_) if cancellation.is_cancelled() => return Ok(()),
                    Err(err) => return Err(err),
                };
                if fingerprint == last_fingerprint {
                    return Ok(());
                }
                logging::info("Detected new certificates - Restarting apache");
                let result = (|| -> Result<()> {
                    let mut child =
                        process::spawn_command(apachectl(&["-k", "restart"], &environment).stdin(Stdio::null()))?;
                    loop {
                        if cancellation.is_cancelled() {
                            let _ = child.kill();
                            let _ = child.wait();
                            return Ok(());
                        }
                        match child.try_wait().context("wait for Apache restart")? {
                            Some(status) if status.success() => return Ok(()),
                            Some(status) => bail!("Apache restart failed: {status}"),
                            None => thread::sleep(Duration::from_millis(20)),
                        }
                    }
                })();
                match result {
                    Ok(()) => {
                        last_fingerprint = fingerprint;
                        return Ok(());
                    }
                    Err(err) => logging::error(&format!("Certificate reload failed: {err:#}")),
                }
                if cancellation.wait(Duration::from_secs(5)) {
                    return Ok(());
                }
            }
        };
        let result = check().and_then(|()| {
            watcher.watch(|path, _| {
                if matches!(path.file_name().and_then(|name| name.to_str()), Some("fullchain.pem" | "privkey.pem")) {
                    check()?;
                }
                Ok(())
            })
        });
        if let Err(err) = result {
            if !cancellation.is_cancelled() {
                logging::error(&format!("{err:#}"));
            }
        }
        let _ = watcher.close();
    });
}
