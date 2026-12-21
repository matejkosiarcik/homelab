use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, envsubst, process, volume};

mod utils;

const TIMEOUT_VARIABLE: &str = "STUNNEL_TIMEOUT_CLOSE";
const CONFIG: &str = "/homelab/tmpfs/stunnel.conf";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    // check_volume_directory 'rw' '/homelab/tmpfs'
    volume::check_writable_directories(&["/homelab/logs/healthcheck", "/homelab/tmpfs"])?;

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
    ensure!(timeout.bytes().all(|byte| byte.is_ascii_digit()), "{timeout_error}");

    // config_in='/homelab/stunnel.conf'
    // config_out='/homelab/tmpfs/stunnel.conf'
    // envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}"
    envsubst::render_file_with_env("/homelab/stunnel.conf", CONFIG, &[(TIMEOUT_VARIABLE, &timeout)])?;

    process::exit_on_failure(utils::supervise(&timeout)?)
}
