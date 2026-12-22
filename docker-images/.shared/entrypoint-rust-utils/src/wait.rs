use crate::logging;
use anyhow::{Context, Result, bail};
use std::{
    fs,
    path::Path,
    sync::{Arc, Condvar, Mutex},
    time::{Duration, Instant},
};

/// Exit status used by the `timeout` utility
pub const TIMEOUT_EXIT_CODE: i32 = 124;

#[derive(Clone, Default)]
pub struct Cancellation {
    state: Arc<(Mutex<bool>, Condvar)>,
    deadline: Option<Instant>,
}

impl Cancellation {
    pub fn new() -> Self {
        Self::default()
    }
    pub fn with_timeout(timeout: Duration) -> Self {
        Self {
            deadline: Instant::now().checked_add(timeout),
            ..Self::new()
        }
    }
    pub fn timeout(&self, timeout: Duration) -> Self {
        let deadline = Instant::now().checked_add(timeout);
        Self {
            state: Arc::clone(&self.state),
            deadline: match (self.deadline, deadline) {
                (Some(parent), Some(child)) => Some(parent.min(child)),
                (Some(parent), None) => Some(parent),
                (None, deadline) => deadline,
            },
        }
    }
    pub fn cancel(&self) {
        let (lock, condition) = &*self.state;
        *lock.lock().unwrap_or_else(|e| e.into_inner()) = true;
        condition.notify_all();
    }
    pub fn is_cancelled(&self) -> bool {
        *self.state.0.lock().unwrap_or_else(|e| e.into_inner())
            || self.deadline.is_some_and(|deadline| Instant::now() >= deadline)
    }
    pub fn wait(&self, duration: Duration) -> bool {
        let (lock, condition) = &*self.state;
        let cancelled = lock.lock().unwrap_or_else(|e| e.into_inner());
        let duration = self
            .deadline
            .map_or(duration, |deadline| duration.min(deadline.saturating_duration_since(Instant::now())));
        let guard = condition
            .wait_timeout_while(cancelled, duration, |cancelled| !*cancelled)
            .unwrap_or_else(|e| e.into_inner());
        drop(guard);
        self.is_cancelled()
    }
}

pub fn until<T, F>(cancellation: &Cancellation, interval: Duration, mut check: F) -> Result<T>
where
    F: FnMut(&Cancellation) -> Result<T>,
{
    if interval.is_zero() {
        bail!("retry interval must be positive");
    }
    let mut last_error = None;
    loop {
        if cancellation.is_cancelled() {
            break;
        }
        let result = check(cancellation);
        if cancellation.is_cancelled() {
            last_error = result.err();
            break;
        }
        match result {
            Ok(value) => return Ok(value),
            Err(err) => last_error = Some(err),
        }
        if cancellation.wait(interval) {
            break;
        }
    }
    match last_error {
        Some(err) => bail!("readiness check stopped: cancelled or deadline exceeded: {err:#}"),
        None => bail!("readiness check stopped: cancelled or deadline exceeded"),
    }
}

/// Wait until a path exists, checking immediately and then every second
pub fn until_exists(timeout: Duration, path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    until(&Cancellation::with_timeout(timeout), Duration::from_secs(1), |_| {
        fs::metadata(path).with_context(|| format!("inspect {}", path.display()))?;
        Ok(())
    })
}

/// Log a timeout error and exit like the `timeout` utility when waiting failed
pub fn exit_on_timeout<T>(result: Result<T>, message: &str) -> T {
    match result {
        Ok(value) => value,
        Err(_) => {
            logging::error(&format!("Timeout error: {message}"));
            std::process::exit(TIMEOUT_EXIT_CODE);
        }
    }
}
