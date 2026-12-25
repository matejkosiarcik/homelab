use crate::{
    logging, process,
    signals::{self, ShutdownSignal, ShutdownSignals},
    wait::Cancellation,
};
use anyhow::{Context, Result, anyhow, bail, ensure};
use std::{
    iter,
    process::{Child, Command, ExitStatus},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

const POLL_INTERVAL: Duration = Duration::from_millis(100);
const SHUTDOWN_TIMEOUT: Duration = Duration::from_secs(10);

/// Whether a worker may return successfully while the main process is running
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum WorkerLifetime {
    Finite,
    Continuous,
}

struct Worker {
    name: &'static str,
    lifetime: WorkerLifetime,
    handle: JoinHandle<Result<()>>,
}

impl Worker {
    fn join(self) -> Result<()> {
        self.handle
            .join()
            .unwrap_or_else(|_| Err(anyhow!("worker panicked")))
            .with_context(|| format!("{} failed", self.name))
    }
}

/// Run a foreground child alongside workers and optional companion processes
#[derive(Default)]
pub struct Supervisor {
    stop: Cancellation,
    workers: Vec<Worker>,
    companions: Vec<(Duration, Command)>,
}

impl Supervisor {
    pub fn spawn_worker(
        &mut self,
        name: &'static str,
        lifetime: WorkerLifetime,
        work: impl FnOnce(&Cancellation) -> Result<()> + Send + 'static,
    ) -> Result<()> {
        self.spawn_worker_with(name, lifetime, |stop| {
            Ok(thread::Builder::new().name(name.into()).spawn(move || work(&stop))?)
        })
    }

    #[cfg(target_os = "linux")]
    pub fn spawn_worker_as_homelab(
        &mut self,
        name: &'static str,
        lifetime: WorkerLifetime,
        work: impl FnOnce(&Cancellation) -> Result<()> + Send + 'static,
    ) -> Result<()> {
        self.spawn_worker_with(name, lifetime, |stop| crate::su::spawn_as_homelab(move || work(&stop)))
    }

    fn spawn_worker_with(
        &mut self,
        name: &'static str,
        lifetime: WorkerLifetime,
        spawn: impl FnOnce(Cancellation) -> Result<JoinHandle<Result<()>>>,
    ) -> Result<()> {
        let handle = spawn(self.stop.clone()).with_context(|| format!("start {name} worker"))?;
        self.workers.push(Worker { name, lifetime, handle });
        Ok(())
    }

    /// Start a companion after the given delay and treat any early exit as a failure
    pub fn add_companion(&mut self, delay: Duration, command: Command) {
        self.companions.push((delay, command));
    }

    /// Launch the main command, start any additional workers, and return the main child's exit code
    pub fn run(mut self, command: &mut Command, start_workers: impl FnOnce(&mut Self) -> Result<()>) -> Result<i32> {
        let mut signals = ShutdownSignals::new()?;
        let mut main = process::spawn_command(command)?;
        let started = Instant::now();
        let mut companions = Vec::new();
        let result = (|| -> Result<ShutdownSignal> {
            start_workers(&mut self)?;
            loop {
                if let Some(signal) = signals.pending() {
                    return Ok(signal);
                }
                let status = main.try_wait().context("wait for main process")?;
                if status.is_some_and(|status| !status.success()) {
                    return Ok(ShutdownSignal::Terminate);
                }
                for worker in self.workers.extract_if(.., |worker| worker.handle.is_finished()) {
                    let Worker { name, lifetime, .. } = worker;
                    worker.join()?;
                    ensure!(lifetime == WorkerLifetime::Finite, "{name} stopped unexpectedly");
                }
                if status.is_some() {
                    return Ok(ShutdownSignal::Terminate);
                }
                let elapsed = started.elapsed();
                for (_, mut command) in self.companions.extract_if(.., |(delay, _)| elapsed >= *delay) {
                    let name = command.get_program().to_string_lossy().into_owned();
                    companions.push((name, process::spawn_command(&mut command)?));
                }
                for (name, child) in &mut companions {
                    if let Some(status) = child.try_wait().with_context(|| format!("wait for {name}"))? {
                        bail!("{name} exited with {status}");
                    }
                }
                thread::sleep(POLL_INTERVAL);
            }
        })();

        let signal = result.as_ref().copied().unwrap_or(ShutdownSignal::Terminate);
        for child in iter::once(&mut main).chain(companions.iter_mut().map(|(_, child)| child)) {
            if let Err(error) = signals::signal_child(child, signal) {
                logging::error(&format!("{error:#}"));
            }
        }
        let deadline = Instant::now() + SHUTDOWN_TIMEOUT;
        let status = reap(&mut main, deadline).context("shut down main process");
        for (name, mut child) in companions {
            if let Err(error) = reap(&mut child, deadline) {
                logging::error(&format!("shut down {name}: {error:#}"));
            }
        }
        self.stop_workers(deadline);
        result?;
        Ok(process::status_code(status?))
    }

    fn stop_workers(&mut self, deadline: Instant) {
        self.stop.cancel();
        while !self.workers.is_empty() {
            for worker in self.workers.extract_if(.., |worker| worker.handle.is_finished()) {
                if let Err(error) = worker.join() {
                    logging::error(&format!("{error:#}"));
                }
            }
            if self.workers.is_empty() {
                break;
            }
            let remaining = deadline.saturating_duration_since(Instant::now());
            if remaining.is_zero() {
                for worker in self.workers.drain(..) {
                    logging::warn(&format!("{} worker did not stop after cancellation", worker.name));
                }
                break;
            }
            thread::sleep(remaining.min(POLL_INTERVAL));
        }
    }
}

impl Drop for Supervisor {
    fn drop(&mut self) {
        self.stop_workers(Instant::now() + SHUTDOWN_TIMEOUT);
    }
}

fn reap(child: &mut Child, deadline: Instant) -> Result<ExitStatus> {
    loop {
        if let Some(status) = child.try_wait().context("poll child during shutdown")? {
            return Ok(status);
        }
        let remaining = deadline.saturating_duration_since(Instant::now());
        if remaining.is_zero() {
            child.kill().context("kill unresponsive child")?;
            return child.wait().context("reap child after kill");
        }
        thread::sleep(remaining.min(POLL_INTERVAL));
    }
}
