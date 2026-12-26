use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, files, healthcheck, logging, process, volume};
use std::{env, fs, process::Command, time::Duration};

mod utils;

const MONGODB_TLS_DIRECTORY: &str = "/run/mongodb-tls";
const MONGODB_TRUSTSTORE: &str = "/run/mongodb-tls/truststore";
const MONGODB_CA_FILE: &str = "/homelab/certs/mongodb-server/ca.crt";

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    let password_file = environment::get("FILE__MONGO_PASS")?;
    let password =
        fs::read_to_string(&password_file).with_context(|| format!("read MongoDB password file {password_file}"))?;
    let password = password.trim_end_matches('\n');
    logging::info("Waiting for MongoDB");
    healthcheck::until_with_env(
        Duration::from_secs(90),
        &[&format!(
            r#"{{url: "mongodb://${{MONGO_HOST}}:${{MONGO_PORT}}/${{MONGO_DBNAME}}", username: "${{MONGO_USER}}", password: "${{MONGO_HEALTHCHECK_PASSWORD}}", mongoAuthSource: "${{MONGO_AUTHSOURCE}}", tlsServerCACert: "{MONGODB_CA_FILE}", tlsClientCert: "/homelab/certs/mongodb-client/unifi/client.crt", tlsClientKey: "/homelab/certs/mongodb-client/unifi/client.key"}}"#
        )],
        &[("MONGO_HEALTHCHECK_PASSWORD", password)],
    )?;
    logging::info("MongoDB is available");

    logging::info("Configuring MongoDB TLS");
    fs::create_dir_all(MONGODB_TLS_DIRECTORY).context("create MongoDB TLS directory")?;
    files::set_mode(MONGODB_TLS_DIRECTORY, 0o755)?;

    let java = utils::find_java()?;
    let java_security = java
        .parent()
        .context("java executable has no parent directory")?
        .join("../lib/security/cacerts");
    files::copy_file(java_security, MONGODB_TRUSTSTORE)?;
    files::set_mode(MONGODB_TRUSTSTORE, 0o644)?;

    process::run_check_exit(
        "keytool",
        [
            "-importcert",
            "-noprompt",
            "-alias",
            "homelab-mongodb",
            "-file",
            MONGODB_CA_FILE,
            "-keystore",
            MONGODB_TRUSTSTORE,
            "-storepass",
            "changeit",
        ],
    )?;

    // Configure the JVM's MongoDB TLS stores
    let passphrase = env::var("MTLS_PASSPHRASE").context("MTLS_PASSPHRASE is unset")?;
    let java_options = environment::get_or_default("JAVA_TOOL_OPTIONS", "")?;
    let java_options = format!(
        "{java_options} -Djavax.net.ssl.trustStore={MONGODB_TRUSTSTORE} -Djavax.net.ssl.trustStorePassword=changeit -Djavax.net.ssl.keyStore=/homelab/certs/mongodb-client/unifi/client.p12 -Djavax.net.ssl.keyStoreType=PKCS12 -Djavax.net.ssl.keyStorePassword={passphrase}"
    );

    // Enable TLS for MongoDB URIs in existing installations
    utils::enable_mongodb_tls("/config/data/system.properties")?;
    logging::info("MongoDB TLS is configured");

    files::copy_directory_contents("/homelab/original/defaults", "/defaults")?;

    fs::create_dir_all("/config/data").context("create /config/data")?;

    utils::install_keystore("/homelab/certs/unifi-server/keystore", "/config/data/keystore")?;

    // The upstream /init must run as PID 1, so it replaces the entrypoint instead of running under a supervisor
    logging::info("Starting UniFi Network Application");
    process::exec_command(Command::new("/init").env("JAVA_TOOL_OPTIONS", java_options))
}
