use crate::{
    logging, process,
    signals::{self, ChildSignal, ForwardSignals, ShutdownSignal, ShutdownSignals},
    wait::Cancellation,
};
use anyhow::{Context, Result, anyhow, bail, ensure};
use std::{
    process::{Child, Command, ExitStatus},
    sync::mpsc::{self, Receiver, Sender},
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

/// How to stop the main process on shutdown
pub enum MainShutdown {
    Signal(ChildSignal),
    Command(Command),
}

struct SignalRequest {
    signal: ChildSignal,
    result: Sender<Result<()>>,
}

/// Request signals to the main process while it is owned by the supervisor
#[derive(Clone)]
pub struct MainControl(Sender<SignalRequest>);

impl MainControl {
    pub fn signal(&self, signal: ChildSignal, cancellation: &Cancellation) -> Result<()> {
        let (sender, receiver) = mpsc::channel();
        self.0
            .send(SignalRequest { signal, result: sender })
            .context("request main process signal")?;
        loop {
            if cancellation.is_cancelled() {
                bail!("main process signal cancelled");
            }
            match receiver.recv_timeout(POLL_INTERVAL) {
                Ok(result) => return result,
                Err(mpsc::RecvTimeoutError::Timeout) => {}
                Err(mpsc::RecvTimeoutError::Disconnected) => bail!("main process signal listener stopped"),
            }
        }
    }
}

struct Worker {
    name: &'static str,
    lifetime: WorkerLifetime,
    handle: JoinHandle<Result<()>>,
}

struct SessionChild {
    name: String,
    child: Child,
    main: bool,
    shutdown: Option<MainShutdown>,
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
    subreaper: bool,
    stop: Cancellation,
    workers: Vec<Worker>,
    companions: Vec<(Duration, Command)>,
    control_requests: Option<Receiver<SignalRequest>>,
    shutdown_action: Option<MainShutdown>,
    session_signals: Option<ShutdownSignals>,
    session_children: Vec<SessionChild>,
    session_shutdown: Option<ShutdownSignal>,
    session_exit_code: Option<i32>,
    forwarded_signals: Option<ForwardSignals>,
}

impl Supervisor {
    /// Register shutdown signals and optionally enable Linux child subreaping
    pub fn new(subreaper: bool) -> Result<Self> {
        let mut supervisor = Self::default();
        supervisor.session_signals = Some(ShutdownSignals::new()?);
        set_subreaper(subreaper)?;
        supervisor.subreaper = subreaper;
        Ok(supervisor)
    }

    /// Start a process immediately and require it to remain alive
    pub fn start_process(&mut self, command: &mut Command) -> Result<()> {
        self.start_session_process(command, false, None)
    }

    /// Start the main process and return its exit status when it exits
    pub fn start_main(&mut self, command: &mut Command) -> Result<()> {
        self.start_session_process(command, true, None)
    }

    /// Start a main process and forward common reload and diagnostic signals to it
    pub fn start_main_forwarding(&mut self, command: &mut Command) -> Result<()> {
        let signals = ForwardSignals::new()?;
        self.start_session_process(command, true, None)?;
        self.forwarded_signals = Some(signals);
        Ok(())
    }

    /// Start a main process with a custom shutdown action and return a signal handle
    pub fn start_managed_main(&mut self, command: &mut Command, shutdown: MainShutdown) -> Result<MainControl> {
        let (sender, receiver) = mpsc::channel();
        self.start_session_process(command, true, Some(shutdown))?;
        self.control_requests = Some(receiver);
        Ok(MainControl(sender))
    }

    fn start_session_process(
        &mut self,
        command: &mut Command,
        main: bool,
        shutdown: Option<MainShutdown>,
    ) -> Result<()> {
        ensure!(self.session_signals.is_some(), "create the supervisor with Supervisor::new");
        ensure!(!main || !self.session_children.iter().any(|child| child.main), "main process already started");
        if self.session_poll()? {
            return Ok(());
        }
        let name = command.get_program().to_string_lossy().into_owned();
        let child = process::spawn_command(command)?;
        self.session_children.push(SessionChild {
            name,
            child,
            main,
            shutdown,
        });
        Ok(())
    }

    /// Wait for a cancellable check while monitoring started processes and shutdown signals
    pub fn wait_for(&mut self, check: impl FnOnce(&Cancellation) -> Result<()> + Send + 'static) -> Result<bool> {
        ensure!(self.session_signals.is_some(), "create the supervisor with Supervisor::new");
        let cancellation = Cancellation::new();
        let worker_cancellation = cancellation.clone();
        let mut worker = Some(
            thread::Builder::new()
                .name("readiness".into())
                .spawn(move || check(&worker_cancellation))
                .context("start readiness worker")?,
        );
        let result = (|| -> Result<bool> {
            loop {
                if self.session_poll()? {
                    return Ok(false);
                }
                if worker.as_ref().is_some_and(JoinHandle::is_finished) {
                    worker
                        .take()
                        .unwrap()
                        .join()
                        .map_err(|_| anyhow!("readiness worker panicked"))??;
                    return Ok(true);
                }
                thread::sleep(POLL_INTERVAL);
            }
        })();
        if let Some(worker) = worker {
            cancellation.cancel();
            let deadline = Instant::now() + SHUTDOWN_TIMEOUT;
            self.stop_session_children(deadline);
            while !worker.is_finished() && Instant::now() < deadline {
                thread::sleep(POLL_INTERVAL);
            }
            if worker.is_finished() {
                if worker.join().is_err() {
                    logging::error("readiness worker panicked during shutdown");
                }
            } else {
                logging::warn("readiness worker did not stop after cancellation");
            }
        }
        result
    }

    /// Monitor started processes until a shutdown signal or process exit
    pub fn run_forever(&mut self) -> Result<i32> {
        ensure!(self.session_signals.is_some(), "create the supervisor with Supervisor::new");
        while !self.session_poll()? {
            thread::sleep(POLL_INTERVAL);
        }
        let deadline = Instant::now() + SHUTDOWN_TIMEOUT;
        self.stop_session_children(deadline);
        self.stop_workers(deadline);
        Ok(self.shutdown_code())
    }

    /// Return the shell-compatible status for the main process or shutdown signal
    pub fn shutdown_code(&self) -> i32 {
        if let Some(code) = self.session_exit_code {
            return code;
        }
        match self.session_shutdown {
            Some(ShutdownSignal::Interrupt) => 130,
            Some(ShutdownSignal::Terminate) => 143,
            None => 0,
        }
    }

    fn session_poll(&mut self) -> Result<bool> {
        if self.subreaper {
            reap_orphans(
                &self
                    .session_children
                    .iter()
                    .map(|child| child.child.id())
                    .collect::<Vec<_>>(),
            )?;
        }
        if self.session_shutdown.is_some() || self.session_exit_code.is_some() {
            return Ok(true);
        }
        if let Some(signal) = self.session_signals.as_mut().and_then(ShutdownSignals::pending) {
            self.session_shutdown = Some(signal);
            return Ok(true);
        }
        let main_status = match self.session_children.iter_mut().find(|child| child.main) {
            Some(process) => process
                .child
                .try_wait()
                .with_context(|| format!("wait for {}", process.name))?,
            None => None,
        };
        if main_status.is_some_and(|status| !status.success()) {
            self.session_exit_code = main_status.map(process::status_code);
            return Ok(true);
        }
        for worker in self.workers.extract_if(.., |worker| worker.handle.is_finished()) {
            let Worker { name, lifetime, .. } = worker;
            worker.join()?;
            ensure!(lifetime == WorkerLifetime::Finite, "{name} stopped unexpectedly");
        }
        if let Some(status) = main_status {
            self.session_exit_code = Some(process::status_code(status));
            return Ok(true);
        }
        for process in self.session_children.iter_mut().filter(|child| !child.main) {
            if let Some(status) = process
                .child
                .try_wait()
                .with_context(|| format!("wait for {}", process.name))?
            {
                bail!("{} exited with {status}", process.name);
            }
        }
        if let (Some(process), Some(signals)) =
            (self.session_children.iter_mut().find(|child| child.main), &mut self.forwarded_signals)
        {
            for signal in signals.pending() {
                signals::send_signal(&process.child, signal)?;
            }
        }
        if let (Some(process), Some(requests)) =
            (self.session_children.iter_mut().find(|child| child.main), &self.control_requests)
        {
            for request in requests.try_iter() {
                let result = signals::send_signal(&process.child, request.signal);
                let _ = request.result.send(result);
            }
        }
        Ok(false)
    }

    fn stop_session_children(&mut self, deadline: Instant) {
        let signal = self.session_shutdown.unwrap_or(ShutdownSignal::Terminate);
        if self.session_children.iter().any(|child| child.shutdown.is_some()) {
            self.stop.cancel();
        }
        for process in &mut self.session_children {
            let result = if process.main {
                shutdown_main(&mut process.child, process.shutdown.take(), signal, deadline)
            } else {
                signals::signal_child(&mut process.child, signal)
            };
            if let Err(error) = result {
                logging::error(&format!("{error:#}"));
                let _ = signals::signal_child(&mut process.child, ShutdownSignal::Terminate);
            }
        }
        for process in &mut self.session_children {
            match reap(&mut process.child, deadline) {
                Ok(status) if process.main && self.session_shutdown.is_some() => {
                    self.session_exit_code = Some(process::status_code(status));
                }
                Ok(_) => {}
                Err(error) => logging::error(&format!("shut down {}: {error:#}", process.name)),
            }
        }
        self.session_children.clear();
        if self.subreaper && self.session_signals.is_some() {
            if let Err(error) = reap_orphans(&[]) {
                logging::error(&format!("reap orphaned children during shutdown: {error:#}"));
            }
        }
    }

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
        let signals = ShutdownSignals::new()?;
        let main = process::spawn_command(command)?;
        self.run_inner(signals, Some(main), None, start_workers)
    }

    /// Run a main process with an explicit shutdown action and a signal handle for its workers
    pub fn run_managed(
        mut self,
        command: &mut Command,
        shutdown: MainShutdown,
        start_workers: impl FnOnce(&mut Self, MainControl) -> Result<()>,
    ) -> Result<i32> {
        let signals = ShutdownSignals::new()?;
        let main = process::spawn_command(command)?;
        let (sender, receiver) = mpsc::channel();
        self.control_requests = Some(receiver);
        self.shutdown_action = Some(shutdown);
        self.run_inner(signals, Some(main), None, |supervisor| start_workers(supervisor, MainControl(sender)))
    }

    /// Run workers without a fixed main process until shutdown or a worker fails
    pub fn run_workers(mut self, start_workers: impl FnOnce(&mut Self) -> Result<()>) -> Result<()> {
        let signals = ShutdownSignals::new()?;
        self.run_inner(signals, None, None, start_workers)?;
        Ok(())
    }

    /// Start companions, wait for readiness, and launch the main command
    pub fn run_when_ready(
        mut self,
        command: Command,
        readiness: impl FnOnce(&Cancellation) -> Result<()> + Send + 'static,
    ) -> Result<i32> {
        let signals = ShutdownSignals::new()?;
        let (ready, receiver) = mpsc::sync_channel(1);
        self.run_inner(signals, None, Some((command, receiver)), |supervisor| {
            supervisor.spawn_worker("readiness", WorkerLifetime::Finite, move |stop| {
                readiness(stop)?;
                if !stop.is_cancelled() {
                    ready.send(()).context("notify supervisor of readiness")?;
                }
                Ok(())
            })
        })
    }

    fn run_inner(
        &mut self,
        mut signals: ShutdownSignals,
        mut main: Option<Child>,
        mut pending_main: Option<(Command, Receiver<()>)>,
        start_workers: impl FnOnce(&mut Self) -> Result<()>,
    ) -> Result<i32> {
        let started = Instant::now();
        let mut companions = Vec::new();
        let result = (|| -> Result<ShutdownSignal> {
            start_workers(self)?;
            loop {
                if self.subreaper {
                    let owned: Vec<_> = main
                        .iter()
                        .map(Child::id)
                        .chain(companions.iter().map(|(_, child): &(String, Child)| child.id()))
                        .collect();
                    reap_orphans(&owned)?;
                }
                if let Some(signal) = signals.pending() {
                    return Ok(signal);
                }
                let status = match &mut main {
                    Some(child) => child.try_wait().context("wait for main process")?,
                    None => None,
                };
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
                if let (Some(child), Some(requests)) = (&mut main, &self.control_requests) {
                    for request in requests.try_iter() {
                        let result = signals::send_signal(child, request.signal);
                        let _ = request.result.send(result);
                    }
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
                if pending_main.as_ref().is_some_and(|(_, ready)| ready.try_recv().is_ok()) {
                    let (mut command, _) = pending_main.take().unwrap();
                    main = Some(process::spawn_command(&mut command)?);
                }
                thread::sleep(POLL_INTERVAL);
            }
        })();

        let signal = result.as_ref().copied().unwrap_or(ShutdownSignal::Terminate);
        let deadline = Instant::now() + SHUTDOWN_TIMEOUT;
        if self.shutdown_action.is_some() {
            self.stop.cancel();
        }
        if let Some(child) = &mut main {
            let shutdown = shutdown_main(child, self.shutdown_action.take(), signal, deadline);
            if let Err(error) = shutdown {
                logging::error(&format!("{error:#}"));
                let _ = signals::signal_child(child, ShutdownSignal::Terminate);
            }
        }
        for child in companions.iter_mut().map(|(_, child)| child) {
            if let Err(error) = signals::signal_child(child, signal) {
                logging::error(&format!("{error:#}"));
            }
        }
        let status = main
            .as_mut()
            .map(|child| reap(child, deadline).context("shut down main process"));
        for (name, mut child) in companions {
            if let Err(error) = reap(&mut child, deadline) {
                logging::error(&format!("shut down {name}: {error:#}"));
            }
        }
        if self.subreaper {
            if let Err(error) = reap_orphans(&[]) {
                logging::error(&format!("reap orphaned children during shutdown: {error:#}"));
            }
        }
        self.stop_workers(deadline);
        result?;
        match status {
            Some(status) => Ok(process::status_code(status?)),
            None if pending_main.is_some() => Ok(match signal {
                ShutdownSignal::Interrupt => 130,
                ShutdownSignal::Terminate => 143,
            }),
            None => Ok(0),
        }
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
        let deadline = Instant::now() + SHUTDOWN_TIMEOUT;
        self.stop_session_children(deadline);
        self.stop_workers(deadline);
    }
}

fn shutdown_main(
    child: &mut Child,
    action: Option<MainShutdown>,
    signal: ShutdownSignal,
    deadline: Instant,
) -> Result<()> {
    match action {
        Some(MainShutdown::Signal(child_signal)) => {
            if child
                .try_wait()
                .context("inspect main process during shutdown")?
                .is_none()
            {
                signals::send_signal(child, child_signal)?;
            }
            Ok(())
        }
        Some(MainShutdown::Command(mut command)) => {
            if child
                .try_wait()
                .context("inspect main process during shutdown")?
                .is_none()
            {
                stop_with_command(&mut command, deadline)?;
            }
            Ok(())
        }
        None => signals::signal_child(child, signal),
    }
}

fn stop_with_command(command: &mut Command, deadline: Instant) -> Result<()> {
    let mut child = process::spawn_command(command).context("start main process shutdown command")?;
    let status = reap(&mut child, deadline).context("wait for main process shutdown command")?;
    ensure!(status.success(), "main process shutdown command exited with {status}");
    Ok(())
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

#[cfg(target_os = "linux")]
fn set_subreaper(enabled: bool) -> Result<()> {
    ensure!(!enabled || unsafe { libc::gettid() == libc::getpid() }, "run the supervisor on the main thread");
    // The subreaper setting is process-wide and remains active until changed
    if unsafe { libc::prctl(libc::PR_SET_CHILD_SUBREAPER, libc::c_int::from(enabled), 0, 0, 0) } == -1 {
        return Err(std::io::Error::last_os_error()).context("configure child subreaper");
    }
    Ok(())
}

#[cfg(not(target_os = "linux"))]
fn set_subreaper(_enabled: bool) -> Result<()> {
    Ok(())
}

#[cfg(target_os = "linux")]
fn reap_orphans(owned: &[u32]) -> Result<()> {
    ensure!(unsafe { libc::gettid() == libc::getpid() }, "run the supervisor on the main thread");
    loop {
        let mut info: libc::siginfo_t = unsafe { std::mem::zeroed() };
        // Restrict waits to this thread's children so workers retain ownership of their subprocesses
        let result = unsafe {
            libc::waitid(libc::P_ALL, 0, &mut info, libc::WEXITED | libc::WNOHANG | libc::WNOWAIT | libc::__WNOTHREAD)
        };
        if result == -1 {
            let error = std::io::Error::last_os_error();
            if error.raw_os_error() == Some(libc::ECHILD) {
                return Ok(());
            }
            if error.kind() == std::io::ErrorKind::Interrupted {
                continue;
            }
            return Err(error).context("inspect orphaned children");
        }
        let pid = unsafe { info.si_pid() };
        if pid == 0 || owned.contains(&(pid as u32)) {
            return Ok(());
        }
        if unsafe { libc::waitpid(pid, std::ptr::null_mut(), libc::WNOHANG | libc::__WNOTHREAD) } == -1 {
            let error = std::io::Error::last_os_error();
            if error.raw_os_error() != Some(libc::ECHILD) && error.kind() != std::io::ErrorKind::Interrupted {
                return Err(error).context("reap orphaned child");
            }
        }
    }
}

#[cfg(not(target_os = "linux"))]
fn reap_orphans(_owned: &[u32]) -> Result<()> {
    Ok(())
}
