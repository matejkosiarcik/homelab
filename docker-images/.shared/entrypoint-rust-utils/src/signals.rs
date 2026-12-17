use crate::wait::Cancellation;
use anyhow::Result;
use signal_hook::{
    consts::signal::SIGTERM,
    iterator::{Handle, Signals},
};
use std::{
    thread::{self, JoinHandle},
    time::Duration,
};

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
