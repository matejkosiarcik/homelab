use entrypoint_utils::prelude::*;
use entrypoint_utils::{
    environment, envsubst, files, log_forwarder, logging, process,
    signals::{self, ShutdownSignal, ShutdownSignals},
    su, volume,
    wait::Cancellation,
};
use std::{
    fs,
    io::Write,
    process::{Child, Command, Stdio},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

struct Forwarders {
    stop: Cancellation,
    workers: Vec<JoinHandle<Result<()>>>,
}

impl Forwarders {
    fn start(&mut self, source: &'static str, destination: &'static str) -> Result<()> {
        let stop = self.stop.clone();
        self.workers
            .push(su::spawn_as_homelab(move || log_forwarder::forward(source, destination, &stop))?);
        Ok(())
    }
}

impl Drop for Forwarders {
    fn drop(&mut self) {
        self.stop.cancel();
        for worker in self.workers.drain(..) {
            match worker.join() {
                Ok(Err(err)) => logging::error(&format!("log forwarder stopped: {err:#}")),
                Err(_) => logging::error("log forwarder panicked"),
                _ => {}
            }
        }
    }
}

fn check_account(variable: &str, path: &str, kind: &str) -> Result<()> {
    let name = environment::get(variable)?;
    let accounts = fs::read_to_string(path).with_context(|| format!("read {path}"))?;
    ensure!(accounts.lines().any(|line| line.split(':').next() == Some(&name)), "{kind} {name} not available");
    Ok(())
}

fn prepare() -> Result<Forwarders> {
    // su --shell='/bin/sh' --command='check_volume_directory ...' 'homelab'
    su::run_as_homelab(|| {
        volume::check_writable_directories(&[
            "/data",
            "/homelab/logs/samba_exporter",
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
    files::touch_files_with_mode(
        [
            "/var/log/samba/samba_smbd.log",
            "/var/log/samba_smbd/samba_smbd.log",
            "/var/log/samba_statusd/samba_statusd.log",
            "/var/log/samba_exporter/samba_exporter.log",
        ],
        0o644,
    )?;

    // start_log_forwarder "${samba_smbd_logfile_original}" "${samba_smbd_logfile_out}"
    // start_log_forwarder "${samba_statusd_logfile_original}" "${samba_statusd_logfile_out}"
    // start_log_forwarder "${samba_exporter_logfile_original}" "${samba_exporter_logfile_out}"
    let mut forwarders = Forwarders {
        stop: Cancellation::new(),
        workers: Vec::new(),
    };
    forwarders.start("/var/log/samba_smbd/samba_smbd.log", "/homelab/logs/samba_smbd/samba_smbd.log")?;
    forwarders.start("/var/log/samba_statusd/samba_statusd.log", "/homelab/logs/samba_statusd/samba_statusd.log")?;
    forwarders
        .start("/var/log/samba_exporter/samba_exporter.log", "/homelab/logs/samba_exporter/samba_exporter.log")?;

    // su --shell='/bin/sh' --command='envsubst ...' 'homelab'
    // su --shell='/bin/sh' --command='install --mode=0444 ...; rm ...' 'homelab'
    su::run_as_homelab(|| envsubst::render_file_with_mode("/homelab/smb.conf", "/homelab/tmpfs/smb.conf", 0o444))?;

    // printf '%s\n%s\n' "${SAMBA_PASSWORD}" "${SAMBA_PASSWORD}" | smbpasswd -s -c "${samba_config_output_file}" -a "${SAMBA_USERNAME}"
    let password = environment::get("SAMBA_PASSWORD")?;
    let username = environment::get("SAMBA_USERNAME")?;
    let mut child = process::spawn_command(
        Command::new("smbpasswd")
            .args(["-s", "-c", "/homelab/tmpfs/smb.conf", "-a", &username])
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
    process::run("testparm", ["-s", "/homelab/tmpfs/smb.conf"]).context("validate Samba config")?;
    Ok(forwarders)
}

fn start_companion(program: &str, logfile: &str) -> Result<Child> {
    let mut command = Command::new(program);
    command.args(["-log-file-path", logfile, "-log-level", "Information"]);
    if program == "samba_exporter" {
        command.arg("-not-expose-pid-data");
    }
    signals::ignore_hangup(&mut command);
    process::spawn_command(&mut command)
}

fn supervise(forwarders: &Forwarders) -> Result<i32> {
    let mut termination = ShutdownSignals::new()?;
    let start = Instant::now();
    let mut statusd = None;
    let mut exporter = None;
    let mut shutdown_signal = ShutdownSignal::Terminate;
    let mut interrupted = false;
    // smbd --foreground --no-process-group --configfile="${samba_config_output_file}" --log-basename='/var/log/samba/'
    logging::info("Starting Samba");
    let mut smbd = process::spawn_command(Command::new("smbd").args([
        "--foreground",
        "--no-process-group",
        "--configfile=/homelab/tmpfs/smb.conf",
        "--log-basename=/var/log/samba/",
    ]))?;
    let result = (|| -> Result<i32> {
        loop {
            if let Some(signal) = termination.pending() {
                shutdown_signal = signal;
                interrupted = true;
                break Ok(0);
            }
            if let Some(status) = smbd.try_wait().context("wait for smbd")? {
                break Ok(process::status_code(status));
            }
            if forwarders.workers.iter().any(JoinHandle::is_finished) {
                bail!("Samba log forwarder stopped unexpectedly");
            }
            if statusd.is_none() && start.elapsed() >= Duration::from_secs(1) {
                match start_companion("samba_statusd", "/var/log/samba_statusd/samba_statusd.log") {
                    Ok(child) => statusd = Some(child),
                    Err(err) => break Err(err),
                }
            }
            if exporter.is_none() && start.elapsed() >= Duration::from_secs(2) {
                match start_companion("samba_exporter", "/var/log/samba_exporter/samba_exporter.log") {
                    Ok(child) => exporter = Some(child),
                    Err(err) => break Err(err),
                }
            }
            for child in [&mut statusd, &mut exporter].into_iter().flatten() {
                if let Some(status) = child.try_wait().context("wait for Samba companion")? {
                    bail!("Samba companion exited with {status}");
                }
            }
            thread::sleep(Duration::from_millis(100));
        }
    })();
    for child in std::iter::once(&mut smbd).chain([&mut statusd, &mut exporter].into_iter().flatten()) {
        if let Err(err) = signals::signal_child(child, shutdown_signal) {
            logging::error(&format!("{err:#}"));
        }
    }
    let deadline = Instant::now() + Duration::from_secs(10);
    let smbd_pid = smbd.id();
    let mut smbd_status = None;
    for child in std::iter::once(&mut smbd).chain([&mut statusd, &mut exporter].into_iter().flatten()) {
        while child.try_wait().ok().flatten().is_none() && Instant::now() < deadline {
            thread::sleep(Duration::from_millis(50));
        }
        if child.try_wait().ok().flatten().is_none() {
            let _ = child.kill();
        }
        let status = child.wait();
        if child.id() == smbd_pid {
            smbd_status = Some(status);
        }
    }
    if interrupted {
        Ok(process::status_code(smbd_status.context("missing smbd status")?.context("wait for smbd")?))
    } else {
        result
    }
}

#[entrypoint]
fn main() -> Result<()> {
    let forwarders = prepare()?;
    let result = supervise(&forwarders);
    drop(forwarders);
    let code = result?;
    if code != 0 {
        std::process::exit(code);
    }
    Ok(())
}
