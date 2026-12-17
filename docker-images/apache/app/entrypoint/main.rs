use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    base64, environment, files, fswatch, logging, process,
    signals::Termination,
    volume,
    wait::{self, Cancellation},
};
use std::{
    env, fs,
    process::{Command, Stdio},
    sync::Arc,
    thread,
    time::Duration,
};

fn prepare_volumes() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/certs/letsencrypt'
    volume::check_readonly_directory("/homelab/certs/letsencrypt")?;

    // check_volume_directory 'rw' '/homelab/logs/apache'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/logs/apache", "/homelab/logs/healthcheck"])?;

    // find '/homelab/users' -type f
    // check_volume_file 'ro' for each user file
    volume::check_readonly_files_recursive("/homelab/users")?;

    // mkdir -p '/homelab/logs/apache'
    // touch '/homelab/logs/apache/generic-access.log' '/homelab/logs/apache/generic-error.log' '/homelab/logs/apache/http-access.log' '/homelab/logs/apache/http-error.log' '/homelab/logs/apache/https-access.log' '/homelab/logs/apache/https-error.log'
    files::touch_files([
        "/homelab/logs/apache/generic-access.log",
        "/homelab/logs/apache/generic-error.log",
        "/homelab/logs/apache/http-access.log",
        "/homelab/logs/apache/http-error.log",
        "/homelab/logs/apache/https-access.log",
        "/homelab/logs/apache/https-error.log",
    ])?;
    Ok(())
}

fn configure_environment() -> Result<Vec<(&'static str, String)>> {
    // if [ "${HOMELAB_ENV-x}" = 'x' ]; then
    // if [ "${HOMELAB_APP_TYPE-x}" = 'x' ]; then
    // if [ "${HOMELAB_APP_EXTERNAL_DOMAIN-x}" = 'x' ]; then
    let homelab_env = environment::get_require_nonempty("HOMELAB_ENV")?;
    let app_type = environment::get_require_nonempty("HOMELAB_APP_TYPE")?;
    let mut host = environment::get_require_nonempty("HOMELAB_APP_EXTERNAL_DOMAIN")?;
    if ["prometheus", "smtp4dev", "vnc"].contains(&app_type.as_str()) {
        let encoded = env::var("HOMELAB_UPSTREAM_BASIC_AUTH")
            .unwrap_or_default()
            .replace(['\r', '\n'], "");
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
    let (force_https, redirect) = if env::var("HOMELAB_FORCE_PROTOCOL").unwrap_or_default() == "HTTP" {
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

fn apachectl(args: &[&str], environment: &[(&str, String)]) -> Command {
    let mut command = Command::new("apachectl");
    process::set_env(&mut command, environment.iter().map(|(name, value)| (*name, value)));
    command.args(args);
    command
}

fn watch_certificates(cancellation: Cancellation, environment: Vec<(&'static str, String)>) {
    // inotifywait --monitor --event modify --format '%w%f' --include 'fullchain\.pem' '/homelab/certs/letsencrypt' | while IFS= read -r _; do
    //     sleep 1
    //     log INFO 'Detected new certificates - Restarting apache'
    //     apachectl -k restart
    // done &
    let watcher = match fswatch::Watcher::new("/homelab/certs/letsencrypt", fswatch::MODIFY, false) {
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
        let result = watcher.watch(|path, _| {
            if path.to_string_lossy().contains("fullchain.pem") {
                thread::sleep(Duration::from_secs(1));
                logging::info("Detected new certificates - Restarting apache");
                if !cancellation.is_cancelled() {
                    if let Ok(mut child) =
                        process::spawn_command(apachectl(&["-k", "restart"], &environment).stdin(Stdio::null()))
                    {
                        loop {
                            if cancellation.is_cancelled() {
                                let _ = child.kill();
                                let _ = child.wait();
                                break;
                            }
                            match child.try_wait() {
                                Ok(Some(_)) | Err(_) => break,
                                Ok(None) => thread::sleep(Duration::from_millis(20)),
                            }
                        }
                    }
                }
            }
            Ok(())
        });
        if let Err(err) = result {
            if !cancellation.is_cancelled() {
                logging::error(&format!("{err:#}"));
            }
        }
        let _ = watcher.close();
    });
}

#[entrypoint]
fn main() -> Result<()> {
    prepare_volumes()?;
    let environment = configure_environment()?;

    // log INFO 'Waiting for certificates before starting'
    // timeout 90s sh -c 'until [ -e "/homelab/certs/letsencrypt/fullchain.pem" ]; do sleep 1; done'
    logging::info("Waiting for certificates before starting");
    let timeout = Cancellation::with_timeout(Duration::from_secs(90));
    if wait::until(&timeout, Duration::from_secs(1), |_| {
        fs::metadata("/homelab/certs/letsencrypt/fullchain.pem")?;
        Ok(())
    })
    .is_err()
    {
        logging::error("Timeout error: Apache certificate did not become available");
        std::process::exit(124);
    }

    // log INFO 'Certificates are available'
    // sleep 1
    logging::info("Certificates are available");
    thread::sleep(Duration::from_secs(1));

    let cancellation = Cancellation::new();
    watch_certificates(cancellation.clone(), environment.clone());

    // trap 'apachectl -k stop; exit 0' TERM
    let termination = match Termination::new() {
        Ok(termination) => termination,
        Err(err) => {
            cancellation.cancel();
            return Err(err);
        }
    };

    // log INFO 'Starting Apache'
    // apachectl -D FOREGROUND &
    // wait "${apache_pid}"
    logging::info("Starting Apache");
    let code = process::start_command(&mut apachectl(&["-D", "FOREGROUND"], &environment)).map(|(_, done)| {
        process::wait_or_cancel(&done, termination.cancellation()).unwrap_or_else(|| {
            if let Ok(mut child) = process::spawn_command(apachectl(&["-k", "stop"], &environment).stdin(Stdio::null()))
            {
                let _ = child.wait();
            }
            0
        })
    });
    cancellation.cancel();
    let code = code?;
    if code != 0 {
        std::process::exit(code);
    }
    Ok(())
}
