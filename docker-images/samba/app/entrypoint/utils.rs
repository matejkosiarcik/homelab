use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    environment, envsubst, files, log_forwarder, logging, process, signals, su,
    supervisor::{Supervisor, WorkerLifetime},
    volume,
};
use std::{
    fs,
    io::Write,
    process::{Command, Stdio},
    time::Duration,
};

use crate::{CONFIG, EXPORTER_LOG, SMBD_LOG, STATUSD_LOG};

fn start_log_forwarder(
    supervisor: &mut Supervisor,
    name: &'static str,
    source: &'static str,
    destination: &'static str,
) -> Result<()> {
    supervisor.spawn_worker_as_homelab(name, WorkerLifetime::Continuous, move |stop| {
        log_forwarder::forward(source, destination, stop)
    })
}

pub(crate) fn check_account(variable: &str, path: &str, kind: &str) -> Result<()> {
    let name = environment::get(variable)?;
    let accounts = fs::read_to_string(path).with_context(|| format!("read {path}"))?;
    ensure!(accounts.lines().any(|line| line.split(':').next() == Some(&name)), "{kind} {name} not available");
    Ok(())
}

pub(crate) fn prepare(supervisor: &mut Supervisor) -> Result<()> {
    // su --shell='/bin/sh' --command='check_volume_directory ...' 'homelab'
    su::run_as_homelab(|| {
        volume::check_writable_directories(&[
            "/data",
            "/homelab/logs/samba_exporter",
            "/homelab/logs/entrypoint",
            "/homelab/logs/healthcheck",
            "/homelab/logs/samba_smbd",
            "/homelab/logs/samba_statusd",
        ])
    })?;

    // if [ ! -d '/var/lib/samba' ]; then exit 1; fi
    volume::check_directory("/var/lib/samba")?;

    // grep --extended-regexp --quiet "^${SAMBA_GROUP}:" '/etc/group'
    // grep --extended-regexp --quiet "^${SAMBA_USERNAME}:" '/etc/passwd'
    check_account("SAMBA_GROUP", "/etc/group", "Group")?;
    check_account("SAMBA_USERNAME", "/etc/passwd", "User")?;

    // install --mode=0644 '/dev/null' "${samba_logfile}"
    files::touch_files_with_mode(["/var/log/samba/samba_smbd.log", SMBD_LOG, STATUSD_LOG, EXPORTER_LOG], 0o644)?;

    // start_log_forwarder "${samba_smbd_logfile_original}" "${samba_smbd_logfile_out}"
    // start_log_forwarder "${samba_statusd_logfile_original}" "${samba_statusd_logfile_out}"
    // start_log_forwarder "${samba_exporter_logfile_original}" "${samba_exporter_logfile_out}"
    start_log_forwarder(supervisor, "smbd log forwarder", SMBD_LOG, "/homelab/logs/samba_smbd/samba_smbd.log")?;
    start_log_forwarder(
        supervisor,
        "samba_statusd log forwarder",
        STATUSD_LOG,
        "/homelab/logs/samba_statusd/samba_statusd.log",
    )?;
    start_log_forwarder(
        supervisor,
        "samba_exporter log forwarder",
        EXPORTER_LOG,
        "/homelab/logs/samba_exporter/samba_exporter.log",
    )?;

    // su --shell='/bin/sh' --command='envsubst ...' 'homelab'
    // su --shell='/bin/sh' --command='install --mode=0444 ...; rm ...' 'homelab'
    su::run_as_homelab(|| envsubst::render_file_with_mode("/homelab/smb.conf", CONFIG, 0o444))?;

    // printf '%s\n%s\n' "${SAMBA_PASSWORD}" "${SAMBA_PASSWORD}" | smbpasswd -s -c "${samba_config_output_file}" -a "${SAMBA_USERNAME}"
    let password = environment::get("SAMBA_PASSWORD")?;
    let username = environment::get("SAMBA_USERNAME")?;
    let mut child = process::spawn_command(
        Command::new("smbpasswd")
            .args(["-s", "-c", CONFIG, "-a", &username])
            .stdin(Stdio::piped()),
    )?;
    let write = child
        .stdin
        .take()
        .context("open smbpasswd input")?
        .write_all(format!("{password}\n{password}\n").as_bytes());
    let status = child.wait().context("wait for smbpasswd")?;
    write.context("write smbpasswd input")?;
    ensure!(status.success(), "smbpasswd exited with {status}");

    // testparm -s "${samba_config_output_file}"
    process::run("testparm", ["-s", CONFIG]).context("validate Samba config")?;
    Ok(())
}

fn companion_command(program: &str, logfile: &str) -> Command {
    let mut command = Command::new(program);
    command.args(["-log-file-path", logfile, "-log-level", "Information"]);
    signals::ignore_hangup(&mut command);
    command
}

pub(crate) fn run(mut supervisor: Supervisor) -> Result<i32> {
    // smbd --foreground --no-process-group --configfile="${samba_config_output_file}" --log-basename='/var/log/samba/'
    logging::info("Starting Samba");
    supervisor.start_main(Command::new("smbd").args([
        "--foreground",
        "--no-process-group",
        &format!("--configfile={CONFIG}"),
        "--log-basename=/var/log/samba/",
    ]))?;

    if !supervisor.wait_for(|stop| {
        stop.wait(Duration::from_secs(1));
        Ok(())
    })? {
        return Ok(supervisor.shutdown_code());
    }
    supervisor.start_process(&mut companion_command("samba_statusd", STATUSD_LOG))?;

    if !supervisor.wait_for(|stop| {
        stop.wait(Duration::from_secs(1));
        Ok(())
    })? {
        return Ok(supervisor.shutdown_code());
    }
    let mut exporter = companion_command("samba_exporter", EXPORTER_LOG);
    exporter.arg("-not-expose-pid-data");
    supervisor.start_process(&mut exporter)?;
    supervisor.run_forever()
}
