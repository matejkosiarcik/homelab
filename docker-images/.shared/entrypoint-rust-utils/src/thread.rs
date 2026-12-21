use anyhow::{Context, Result, anyhow, ensure};
use std::{io, thread};

#[derive(Default)]
#[must_use = "join the group before continuing startup"]
pub struct Group {
    workers: Vec<(&'static str, io::Result<thread::JoinHandle<Result<()>>>)>,
}

impl Group {
    pub fn launch(&mut self, name: &'static str, work: impl FnOnce() -> Result<()> + Send + 'static) {
        self.workers
            .push((name, thread::Builder::new().name(name.into()).spawn(work)));
    }

    pub fn join(self) -> Result<()> {
        let mut failures = Vec::new();
        for (name, worker) in self.workers {
            let result = worker
                .context("could not launch worker")
                .and_then(|worker| worker.join().unwrap_or_else(|_| Err(anyhow!("worker panicked"))));
            if let Err(error) = result {
                failures.push(format!("{name}: {error:#}"));
            }
        }
        ensure!(failures.is_empty(), "{}", failures.join("\n"));
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{sync::mpsc, time::Duration};

    #[test]
    fn launches_workers_before_join() -> Result<()> {
        let (started, first_started) = mpsc::channel();
        let (release, first_can_finish) = mpsc::channel();
        let mut workers = Group::default();
        workers.launch("first", move || {
            started.send(())?;
            first_can_finish.recv_timeout(Duration::from_secs(5))?;
            Ok(())
        });
        first_started.recv_timeout(Duration::from_secs(5))?;
        workers.launch("second", move || {
            release.send(())?;
            Ok(())
        });
        workers.join()
    }

    #[test]
    fn reports_all_failed_workers() {
        let mut workers = Group::default();
        workers.launch("database", || Err(anyhow!("timed out")));
        workers.launch("socket", || panic!("unexpected failure"));

        let error = workers.join().unwrap_err().to_string();
        assert!(error.contains("database: timed out"));
        assert!(error.contains("socket: worker panicked"));
    }
}
