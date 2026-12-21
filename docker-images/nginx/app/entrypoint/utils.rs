use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    base64, environment, envsubst, files, fswatch, logging, process,
    signals::{self, ChildSignal, ShutdownSignals},
    volume,
};
use std::{
    fs,
    process::{Child, Command},
    sync::{Arc, mpsc},
    thread,
    time::{Duration, Instant},
};

pub(crate) const CONFIG_PATH: &str = "/tmp/nginx/nginx.conf";
const CERT_DIR: &str = "/homelab/certs/letsencrypt";
const CERT_PATH: &str = "/homelab/certs/letsencrypt/fullchain.pem";
const KEY_PATH: &str = "/homelab/certs/letsencrypt/privkey.pem";

pub(crate) fn command_output(program: &str, args: &[&str]) -> Result<Vec<u8>> {
    let output = Command::new(program)
        .args(args)
        .output()
        .with_context(|| format!("run {program}"))?;
    if !output.status.success() {
        bail!("{program} failed: {}", String::from_utf8_lossy(&output.stderr).trim());
    }
    Ok(output.stdout)
}

pub(crate) fn certificate_fingerprint() -> Result<Vec<u8>> {
    let certificate_public_key = command_output("openssl", &["x509", "-in", CERT_PATH, "-pubkey", "-noout"])?;
    let key_public_key = command_output("openssl", &["pkey", "-in", KEY_PATH, "-pubout"])?;
    ensure!(certificate_public_key == key_public_key, "certificate and private key do not match");
    let mut fingerprint = fs::read(CERT_PATH).context("read nginx certificate")?;
    fingerprint.extend(fs::read(KEY_PATH).context("read nginx private key")?);
    Ok(fingerprint)
}

pub(crate) fn configure() -> Result<()> {
    // check_volume_directory 'ro' '/homelab/certs/letsencrypt'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/homelab/run/nginx-status-socket'
    volume::check_readonly_directory(CERT_DIR)?;
    volume::check_writable_directories(&["/homelab/logs/healthcheck", "/homelab/run/nginx-status-socket"])?;

    // Validate the credential before substituting it into the nginx config
    let app_type = environment::get_or_default("HOMELAB_APP_TYPE", "")?;
    if ["prometheus", "smtp4dev", "vnc"].contains(&app_type.as_str()) {
        let encoded = environment::get("HOMELAB_UPSTREAM_BASIC_AUTH")?;
        let decoded = base64::decode(&encoded)?;
        ensure!(
            base64::encode(&decoded) == encoded && decoded.starts_with(b"admin:") && decoded.len() > b"admin:".len(),
            "invalid HOMELAB_UPSTREAM_BASIC_AUTH"
        );
    }

    // Configure the external host and port for redirects and forwarding
    let mut host = environment::get_or_default("HOMELAB_APP_EXTERNAL_DOMAIN", "")?;
    ensure!(
        !host.is_empty()
            && host
                .bytes()
                .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'.'))
            && host.as_bytes()[0].is_ascii_alphanumeric(),
        "invalid HOMELAB_APP_EXTERNAL_DOMAIN"
    );
    let mut http_host = host.clone();
    let port = match environment::get_or_default("HOMELAB_ENV", "")?.as_str() {
        "prod" => "443",
        "dev" => {
            http_host.push_str(":8080");
            host.push_str(":8443");
            "8443"
        }
        _ => bail!("invalid HOMELAB_ENV"),
    };
    let force_http = if environment::get_or_default("HOMELAB_FORCE_PROTOCOL", "")? == "HTTP" {
        "1"
    } else {
        "0"
    };

    // Render the nginx config
    logging::info("Rendering config");
    envsubst::render_file_with_env(
        "/etc/nginx/nginx.conf",
        CONFIG_PATH,
        &[
            ("HOMELAB_NGINX_EXTERNAL_HOST", &host),
            ("HOMELAB_NGINX_HTTPS_PORT", port),
            ("HOMELAB_NGINX_HTTP_EXTERNAL_HOST", &http_host),
            ("HOMELAB_NGINX_FORCE_HTTP", force_http),
        ],
    )?;
    files::set_mode(CONFIG_PATH, 0o600)?;
    Ok(())
}

pub(crate) fn start_certificate_watcher()
-> Result<(Arc<fswatch::Watcher>, mpsc::Receiver<()>, mpsc::Receiver<Result<()>>, thread::JoinHandle<()>)> {
    // inotifywait --monitor --event modify --event close_write --event create --event moved_to --include '(fullchain|privkey)\.pem$' '/homelab/certs/letsencrypt'
    let watcher = Arc::new(fswatch::Watcher::new(
        CERT_DIR,
        fswatch::MODIFY | fswatch::CLOSE_WRITE | fswatch::CREATE | fswatch::MOVE,
        false,
    )?);
    let (events_sender, events_receiver) = mpsc::channel();
    let (done_sender, done_receiver) = mpsc::channel();
    let watcher_thread = {
        let watcher = Arc::clone(&watcher);
        thread::spawn(move || {
            let result = watcher.watch(|path, _| {
                let filename = path.file_name().and_then(|name| name.to_str());
                if matches!(filename, Some("fullchain.pem" | "privkey.pem")) {
                    events_sender.send(()).context("send certificate event")?;
                }
                Ok(())
            });
            let _ = done_sender.send(result);
        })
    };
    Ok((watcher, events_receiver, done_receiver, watcher_thread))
}

pub(crate) fn supervise(
    child: &mut Child,
    events: &mpsc::Receiver<()>,
    watcher_done: &mpsc::Receiver<Result<()>>,
    signals: &mut ShutdownSignals,
    mut last_fingerprint: Vec<u8>,
) -> Result<()> {
    let mut reload_at = Some(Instant::now() + Duration::from_secs(1));
    loop {
        if signals.pending().is_some() {
            signals::send_signal(child, ChildSignal::Quit)?;
            return Ok(());
        }

        match watcher_done.try_recv() {
            Ok(Ok(())) => bail!("certificate watcher exited unexpectedly"),
            Ok(Err(err)) => return Err(err).context("watch nginx certificates"),
            Err(mpsc::TryRecvError::Disconnected) => bail!("certificate watcher stopped unexpectedly"),
            Err(mpsc::TryRecvError::Empty) => {}
        }

        if let Some(status) = child.try_wait().context("inspect nginx process")? {
            return process::exit_on_failure(process::status_code(status));
        }

        if events.try_recv().is_ok() {
            reload_at = Some(Instant::now() + Duration::from_secs(1));
        }

        if reload_at.is_some_and(|deadline| Instant::now() >= deadline) {
            reload_at = None;
            let fingerprint = match certificate_fingerprint() {
                Ok(fingerprint) => fingerprint,
                Err(_) => {
                    reload_at = Some(Instant::now() + Duration::from_secs(5));
                    thread::sleep(Duration::from_millis(100));
                    continue;
                }
            };
            if fingerprint != last_fingerprint {
                if process::run("nginx", ["-t", "-c", CONFIG_PATH]).is_err() {
                    logging::error("Certificate reload validation failed");
                    reload_at = Some(Instant::now() + Duration::from_secs(5));
                } else if let Err(err) = signals::send_signal(child, ChildSignal::Hangup) {
                    logging::error(&format!("Certificate reload failed: {err:#}"));
                    reload_at = Some(Instant::now() + Duration::from_secs(5));
                } else {
                    last_fingerprint = fingerprint;
                    logging::info("Reloaded nginx after certificate change");
                }
            }
        }
        thread::sleep(Duration::from_millis(100));
    }
}
