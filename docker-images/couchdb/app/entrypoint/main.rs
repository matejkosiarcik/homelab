use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{base64, environment, envsubst, files, logging, process, volume};
use std::{path::Path, process::Command};

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // mkdir -p '/opt/couchdb/etc/local.d'
    // cp -R '/homelab/original/opt/couchdb/etc/local.d/.' '/opt/couchdb/etc/local.d'
    let directory = Path::new("/opt/couchdb/etc/local.d");
    files::copy_directory_contents("/homelab/original/opt/couchdb/etc/local.d", directory)?;

    // HMAC_KEY_BASE64="$(printf '%s' "${HMAC_KEY}" | base64 | tr -d '\n')"
    // export HMAC_KEY_BASE64
    let key = environment::get_os("HMAC_KEY")?;
    use std::os::unix::ffi::OsStrExt;
    let encoded = base64::encode(key.as_bytes());

    // tmpdir="$(mktemp -d)"
    // envsubst -no-digit -no-unset -no-empty -i "${config_file}" -o "${config_file_tmp}"
    // mv "${config_file_tmp}" "${config_file}"
    // rm -rf "${tmpdir}"
    let config = directory.join("jwt.ini");
    envsubst::render_file_with_env(&config, &config, &[("HMAC_KEY_BASE64", &encoded)])?;

    // exec tini -- '/docker-entrypoint.sh' '/opt/couchdb/bin/couchdb'
    logging::info("Starting CouchDB");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(
        Command::new("tini")
            .args(["--", "/docker-entrypoint.sh", "/opt/couchdb/bin/couchdb"])
            .env("HMAC_KEY_BASE64", encoded),
    )?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
