use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, envsubst, healthcheck, logging, process, supervisor::Supervisor, volume, wait};
use std::{
    process::{Command, Stdio},
    time::Duration,
};

const TIMEOUT_VARIABLE: &str = "STUNNEL_TIMEOUT_CLOSE";
const CONFIG: &str = "/homelab/tmpfs/stunnel.conf";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/homelab/tmpfs'
    volume::check_writable_directories(&[
        "/homelab/logs/entrypoint",
        "/homelab/logs/healthcheck",
        "/homelab/tmpfs",
    ])?;

    // check_volume_file 'ro' '/homelab/tls-certs/server/server.crt'
    // check_volume_file 'ro' '/homelab/tls-certs/server/server.key'
    // check_volume_file 'ro' '/homelab/tls-certs/server/client-ca.crt'
    volume::check_readonly_files(&[
        "/homelab/tls-certs/server/server.crt",
        "/homelab/tls-certs/server/server.key",
        "/homelab/tls-certs/server/client-ca.crt",
    ])?;

    // STUNNEL_TIMEOUT_CLOSE="${STUNNEL_TIMEOUT_CLOSE:-900}"
    // export STUNNEL_TIMEOUT_CLOSE
    // case "${STUNNEL_TIMEOUT_CLOSE}" in
    // *[!0-9]*)
    //     log ERROR 'STUNNEL_TIMEOUT_CLOSE must be a number of seconds'
    //     exit 1
    //     ;;
    // esac
    let timeout_error = "STUNNEL_TIMEOUT_CLOSE must be a number of seconds";
    let timeout = environment::get_or_default(TIMEOUT_VARIABLE, "900").context(timeout_error)?;
    ensure!(timeout.bytes().all(|byte| byte.is_ascii_digit()), "{timeout_error}, got {timeout}");

    // config_in='/homelab/stunnel.conf'
    // config_out='/homelab/tmpfs/stunnel.conf'
    // envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}"
    envsubst::render_file_with_env("/homelab/stunnel.conf", CONFIG, &[(TIMEOUT_VARIABLE, &timeout)])?;

    let mut supervisor = Supervisor::new(false)?;

    // '/docker-entrypoint.sh' &
    logging::info("Starting HAProxy");
    let mut haproxy = Command::new("/docker-entrypoint.sh");
    haproxy.env(TIMEOUT_VARIABLE, &timeout).stdin(Stdio::null());
    supervisor.start_process(&mut haproxy)?;

    // timeout 90s sh -c 'until healthcheck --endpoint "${1}"; do sleep 1; done' sh '{url: "http://127.0.0.1:2376/_ping", body: "OK"}'
    logging::info("Waiting for the Docker API");
    if !supervisor.wait_for(|stop| {
        let timeout = stop.timeout(Duration::from_secs(90));
        wait::until(&timeout, Duration::from_secs(1), |stop| {
            healthcheck::check(stop, &[r#"{url: "http://127.0.0.1:2376/_ping", body: "OK"}"#])
        })
        .context("wait for Docker API")
    })? {
        let code = supervisor.shutdown_code();
        drop(supervisor);
        return process::exit_on_failure(code);
    }
    logging::info("Docker API is available");

    // stunnel "${config_out}" &
    logging::info("Starting stunnel");
    let mut stunnel = Command::new("stunnel");
    stunnel.arg(CONFIG).env(TIMEOUT_VARIABLE, &timeout).stdin(Stdio::null());
    supervisor.start_process(&mut stunnel)?;

    // wait "${haproxy_pid}" "${stunnel_pid}"
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
