use crate::wait::Cancellation;
use anyhow::{Context, Result};
use signal_hook::{
    consts::signal::{SIGCHLD, SIGHUP, SIGINT, SIGTERM},
    iterator::{Handle, Signals},
};
use std::{
    io,
    os::unix::process::CommandExt,
    process::{Child, Command, ExitStatus},
    thread::{self, JoinHandle},
    time::Duration,
};

/// A termination signal that can be forwarded to a child process
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ShutdownSignal {
    Interrupt,
    Terminate,
}

impl ShutdownSignal {
    fn child_signal(self) -> ChildSignal {
        match self {
            Self::Interrupt => ChildSignal::Interrupt,
            Self::Terminate => ChildSignal::Terminate,
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ChildSignal {
    Hangup,
    Interrupt,
    Quit,
    Terminate,
    User1,
    User2,
    WindowChange,
}

impl ChildSignal {
    fn number(self) -> i32 {
        match self {
            Self::Hangup => SIGHUP,
            Self::Interrupt => SIGINT,
            Self::Quit => libc::SIGQUIT,
            Self::Terminate => SIGTERM,
            Self::User1 => libc::SIGUSR1,
            Self::User2 => libc::SIGUSR2,
            Self::WindowChange => libc::SIGWINCH,
        }
    }
}

/// Observe signals that should be passed through to a main process
pub(crate) struct ForwardSignals(Signals);

impl ForwardSignals {
    pub(crate) fn new() -> Result<Self> {
        Ok(Self(
            Signals::new([SIGHUP, libc::SIGQUIT, libc::SIGUSR1, libc::SIGUSR2, libc::SIGWINCH])
                .context("register forwarded signals")?,
        ))
    }

    pub(crate) fn pending(&mut self) -> impl Iterator<Item = ChildSignal> + '_ {
        self.0.pending().filter_map(|signal| match signal {
            SIGHUP => Some(ChildSignal::Hangup),
            libc::SIGQUIT => Some(ChildSignal::Quit),
            libc::SIGUSR1 => Some(ChildSignal::User1),
            libc::SIGUSR2 => Some(ChildSignal::User2),
            libc::SIGWINCH => Some(ChildSignal::WindowChange),
            _ => None,
        })
    }
}

/// Observe SIGINT and SIGTERM without starting a background thread
pub struct ShutdownSignals(Signals);

impl ShutdownSignals {
    pub fn new() -> Result<Self> {
        Ok(Self(Signals::new([SIGTERM, SIGINT]).context("register termination signals")?))
    }

    pub fn pending(&mut self) -> Option<ShutdownSignal> {
        self.0.pending().find_map(|signal| match signal {
            SIGINT => Some(ShutdownSignal::Interrupt),
            SIGTERM => Some(ShutdownSignal::Terminate),
            _ => None,
        })
    }

    pub(crate) fn wait(mut self) -> Result<i32> {
        self.0.forever().next().context("shutdown signal listener closed")
    }
}

/// Wait for a child to exit while forwarding SIGINT and SIGTERM
pub struct ChildSignals(Signals);

impl ChildSignals {
    /// Register before spawning the child so early shutdown signals are retained
    pub fn new() -> Result<Self> {
        Ok(Self(Signals::new([SIGCHLD, SIGINT, SIGTERM]).context("register child signals")?))
    }

    pub fn wait(mut self, child: &mut Child) -> Result<ExitStatus> {
        if let Some(status) = child.try_wait().context("inspect child process")? {
            return Ok(status);
        }
        for signal in self.0.forever() {
            match signal {
                SIGINT => send_signal(child, ChildSignal::Interrupt)?,
                SIGTERM => send_signal(child, ChildSignal::Terminate)?,
                _ => {}
            }
            if let Some(status) = child.try_wait().context("inspect child process")? {
                return Ok(status);
            }
        }
        anyhow::bail!("child signal listener closed")
    }
}

/// Configure a child process to ignore SIGHUP after it starts
pub fn ignore_hangup(command: &mut Command) -> &mut Command {
    // SAFETY: The pre-exec callback only changes the signal disposition and reports an OS error
    unsafe {
        command.pre_exec(|| {
            if libc::signal(SIGHUP, libc::SIG_IGN) == libc::SIG_ERR {
                return Err(io::Error::last_os_error());
            }
            Ok(())
        });
    }
    command
}

/// Send a termination signal unless the child has already exited
pub fn signal_child(child: &mut Child, signal: ShutdownSignal) -> Result<()> {
    let child_id = child.id();
    if child
        .try_wait()
        .with_context(|| format!("inspect child {child_id} before sending signal"))?
        .is_some()
    {
        return Ok(());
    }
    send_signal(child, signal.child_signal())
}

/// Send a signal to an unreaped child process, ignoring ESRCH if it has exited
pub fn send_signal(child: &Child, signal: ChildSignal) -> Result<()> {
    let child_id = child.id();
    let pid = i32::try_from(child_id).context("convert child process ID")?;
    // SAFETY: The caller must not reap the child before this call, so its PID cannot be reused
    if unsafe { libc::kill(pid, signal.number()) } == -1 {
        let err = io::Error::last_os_error();
        if err.raw_os_error() != Some(libc::ESRCH) {
            return Err(err).with_context(|| format!("send {signal:?} to child {pid}"));
        }
    }
    Ok(())
}

pub struct TerminationRegistration(Signals);

impl TerminationRegistration {
    pub fn new() -> Result<Self> {
        Ok(Self(Signals::new([SIGTERM])?))
    }

    pub fn start(mut self) -> Termination {
        let handle = self.0.handle();
        let cancellation = Cancellation::new();
        let signal_cancel = cancellation.clone();
        let worker = thread::spawn(move || {
            if self.0.forever().next().is_some() {
                signal_cancel.cancel();
            }
        });
        Termination {
            handle,
            cancellation,
            worker: Some(worker),
        }
    }
}

pub struct Termination {
    handle: Handle,
    cancellation: Cancellation,
    worker: Option<JoinHandle<()>>,
}

impl Termination {
    pub fn new() -> Result<Self> {
        Ok(TerminationRegistration::new()?.start())
    }

    pub fn is_terminated(&self) -> bool {
        self.cancellation.is_cancelled()
    }

    pub fn cancellation(&self) -> &Cancellation {
        &self.cancellation
    }

    pub fn timeout(&self, duration: Duration) -> Cancellation {
        self.cancellation.timeout(duration)
    }
}

impl Drop for Termination {
    fn drop(&mut self) {
        self.handle.close();
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
    }
}
