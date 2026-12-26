//! Cron job wrapper for executable main functions

use crate::duration;
use anyhow::{Context, Result, bail};
use chrono::{Local, Utc};
use std::{
    env,
    fs::{self, File, OpenOptions},
    io::{self, Read, Seek, SeekFrom, Write},
    os::fd::AsRawFd,
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::Duration,
};

const LOCK: &str = "/tmp/cron.lockdir";

struct JobLog {
    path: PathBuf,
}

impl JobLog {
    fn log(&self, level: &str, message: &str) -> Result<()> {
        let mut file = OpenOptions::new().append(true).open(&self.path)?;
        let timestamp = Utc::now().format("%Y-%m-%dT%H:%M:%S%.3fZ");
        for line in message.lines() {
            let line = format!("{timestamp} [{level}]: {line}\n");
            io::stderr().write_all(line.as_bytes())?;
            file.write_all(line.as_bytes())?;
        }
        Ok(())
    }
}

struct Lock;
impl Drop for Lock {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(LOCK);
    }
}

fn signal(log: &JobLog, url: &str, body: Option<Vec<u8>>) -> Result<()> {
    let client = reqwest::blocking::Client::builder()
        .timeout(Duration::from_secs(10))
        .build()?;
    for attempt in 0..2 {
        let mut request = client.post(url);
        if let Some(body) = &body {
            request = request.body(body.clone());
        }
        match request.send().and_then(|response| response.error_for_status()) {
            Ok(_) => return Ok(()),
            Err(error) if attempt == 1 => {
                log.log("WARNING", &format!("Failed to send Healthchecks signal: {error}"))?
            }
            Err(_) => {}
        }
    }
    Ok(())
}

// Restore both descriptors before emitting wrapper messages or returning an error
struct Redirect {
    stdout: File,
    stderr: File,
}
impl Drop for Redirect {
    fn drop(&mut self) {
        unsafe {
            libc::dup2(self.stdout.as_raw_fd(), libc::STDOUT_FILENO);
            libc::dup2(self.stderr.as_raw_fd(), libc::STDERR_FILENO);
        }
    }
}

fn duplicate(fd: libc::c_int) -> Result<File> {
    use std::os::fd::FromRawFd;
    let copy = unsafe { libc::dup(fd) };
    if copy < 0 {
        return Err(io::Error::last_os_error().into());
    }
    Ok(unsafe { File::from_raw_fd(copy) })
}

fn run_job<F>(job: F, timeout: Duration, path: &Path) -> Result<i32>
where
    F: FnOnce() -> Result<()> + Send + 'static,
{
    let output = OpenOptions::new().append(true).open(path)?;
    let redirect = Redirect {
        stdout: duplicate(libc::STDOUT_FILENO)?,
        stderr: duplicate(libc::STDERR_FILENO)?,
    };
    let mut relay_output = redirect.stderr.try_clone()?;
    let mut reader = File::open(path)?;
    reader.seek(SeekFrom::End(0))?;
    let stop = Arc::new(AtomicBool::new(false));
    let relay_stop = Arc::clone(&stop);
    let relay = thread::spawn(move || -> io::Result<()> {
        loop {
            io::copy(&mut reader, &mut relay_output)?;
            relay_output.flush()?;
            if relay_stop.load(Ordering::Acquire) {
                break;
            }
            thread::sleep(Duration::from_millis(50));
        }
        Ok(())
    });
    if unsafe { libc::dup2(output.as_raw_fd(), libc::STDOUT_FILENO) } < 0
        || unsafe { libc::dup2(output.as_raw_fd(), libc::STDERR_FILENO) } < 0
    {
        stop.store(true, Ordering::Release);
        drop(redirect);
        let _ = relay.join();
        return Err(io::Error::last_os_error().into());
    }
    let (sender, receiver) = mpsc::sync_channel(1);
    let worker = thread::spawn(move || {
        let status = match std::panic::catch_unwind(std::panic::AssertUnwindSafe(job)) {
            Ok(Ok(())) => 0,
            Ok(Err(error)) => {
                eprintln!("{error:#}");
                1
            }
            Err(_) => 1,
        };
        let _ = io::stdout().flush();
        let _ = io::stderr().flush();
        let _ = sender.send(status);
    });
    let result = if timeout.is_zero() {
        receiver.recv().map_err(|_| mpsc::RecvTimeoutError::Disconnected)
    } else {
        receiver.recv_timeout(timeout)
    };
    let status = match result {
        Ok(status) => {
            let _ = worker.join();
            status
        }
        Err(mpsc::RecvTimeoutError::Timeout) => 124,
        Err(mpsc::RecvTimeoutError::Disconnected) => {
            let _ = worker.join();
            1
        }
    };
    drop(redirect);
    stop.store(true, Ordering::Release);
    relay
        .join()
        .map_err(|_| anyhow::anyhow!("cron output relay panicked"))??;
    Ok(status)
}

fn run<F>(job: F) -> Result<i32>
where
    F: FnOnce() -> Result<()> + Send + 'static,
{
    let cron = env::var("CRON").unwrap_or_else(|_| "nothing".into());
    if cron != "0" && cron != "1" {
        bail!("CRON must be set to 0 or 1, got: {cron}");
    }
    let id = Local::now().format("%Y-%m-%d_%H-%M-%S%.3f").to_string();
    let dir = Path::new("/homelab/logs/cron").join(&id);
    fs::create_dir_all(&dir)?;
    let status_path = dir.join("status.txt");
    fs::write(&status_path, b"0\n")?;
    fs::set_permissions(&status_path, fs::Permissions::from_mode(0o644))?;
    let log = JobLog {
        path: dir.join("output.txt"),
    };
    OpenOptions::new().create(true).append(true).open(&log.path)?;
    log.log("INFO", &format!("Running job with ID {id}"))?;
    let url = env::var("HOMELAB_HEALTHCHECK_URL").unwrap_or_default();
    if url.is_empty() {
        if env::var("HOMELAB_ENV").context("HOMELAB_ENV unset")? == "prod" {
            log.log("ERROR", "HOMELAB_HEALTHCHECK_URL unset")?;
            return Ok(1);
        }
        log.log("WARNING", "HOMELAB_HEALTHCHECK_URL unset")?;
    } else {
        log.log("INFO", "Sending Healthchecks start signal")?;
        signal(&log, &format!("{url}/start"), None)?;
    }
    if cron == "1" {
        let mut bytes = [0; 8];
        File::open("/dev/urandom")?.read_exact(&mut bytes)?;
        let delay = 1 + u64::from_ne_bytes(bytes) % 60;
        log.log("INFO", &format!("Waiting {delay}s before starting cron job"))?;
        thread::sleep(Duration::from_secs(delay));
    }
    if fs::create_dir(LOCK).is_err() {
        log.log("ERROR", "Another instance of the script is already running. Exiting.")?;
        return Ok(1);
    }
    let _lock = Lock;
    let timeout = duration::parse(&env::var("HOMELAB_CRON_TIMEOUT").unwrap_or_else(|_| "15m".into()))?;
    let status = run_job(job, timeout, &log.path)?;
    fs::write(status_path, format!("{status}\n"))?;
    if status == 0 {
        log.log("INFO", "Job completed successfully")?;
    } else {
        log.log("ERROR", &format!("Job failed with status {status}"))?;
    }
    if !url.is_empty() {
        log.log("INFO", &format!("Sending Healthchecks completion signal with status {status}"))?;
        signal(&log, &format!("{url}/{status}"), Some(fs::read(&log.path)?))?;
    }
    Ok(status)
}

/// Run a cron job and exit the process with its status, including 124 on timeout
///
/// The callback runs on a separate thread. A timed-out callback cannot be stopped safely and may
/// continue until this function exits the process, so it must not rely on running destructors
pub fn main<F>(job: F) -> !
where
    F: FnOnce() -> Result<()> + Send + 'static,
{
    let status = match run(job) {
        Ok(status) => status,
        Err(error) => {
            eprintln!("{error:#}");
            1
        }
    };
    std::process::exit(status)
}
