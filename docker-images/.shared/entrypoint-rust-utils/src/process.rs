use crate::{signals::ShutdownSignals, wait::Cancellation};
use anyhow::{Context, Result};
use std::{
    ffi::OsStr,
    os::unix::process::{CommandExt, ExitStatusExt},
    process::{Child, Command, ExitStatus, Stdio},
    sync::mpsc::{self, Receiver},
    thread,
    time::Duration,
};

#[derive(Debug)]
pub struct ChildExit(pub ExitStatus);
impl std::fmt::Display for ChildExit {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "child process exited with {}", self.0)
    }
}
impl std::error::Error for ChildExit {}

pub fn run<I, S>(command: &str, args: I) -> Result<ExitStatus>
where
    I: IntoIterator<Item = S>,
    S: AsRef<OsStr>,
{
    run_command(Command::new(command).args(args))
}

pub fn run_command(command: &mut Command) -> Result<ExitStatus> {
    command
        .stdin(Stdio::inherit())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit());
    let mut child = spawn_command(command)?;
    let status = child.wait().context("wait for child process")?;
    if !status.success() {
        return Err(ChildExit(status).into());
    }
    Ok(status)
}

pub fn run_check_exit<I, S>(command: &str, args: I) -> Result<()>
where
    I: IntoIterator<Item = S>,
    S: AsRef<OsStr>,
{
    run_command_check_exit(Command::new(command).args(args).stdin(Stdio::null()))
}

/// Run a configured command without changing its standard streams and exit with its status on failure
pub fn run_command_check_exit(command: &mut Command) -> Result<()> {
    let program = command.get_program().to_string_lossy().into_owned();
    let status = spawn_command(command)?
        .wait()
        .with_context(|| format!("wait for {program}"))?;
    exit_on_failure(status_code(status))
}

/// Exit the current process with a nonzero status code, or return successfully for zero
pub fn exit_on_failure(code: i32) -> Result<()> {
    if code != 0 {
        std::process::exit(code);
    }
    Ok(())
}

/// Spawn a configured command without changing its standard streams or environment
pub fn spawn_command(command: &mut Command) -> Result<Child> {
    let program = command.get_program().to_string_lossy().into_owned();
    command.spawn().with_context(|| format!("start {program}"))
}

pub fn start<I, S>(command: &str, args: I) -> Result<(u32, Receiver<std::io::Result<ExitStatus>>)>
where
    I: IntoIterator<Item = S>,
    S: AsRef<OsStr>,
{
    start_command(Command::new(command).args(args))
}

/// Set environment variables for a child command without changing the current process
pub fn set_env<I, K, V>(command: &mut Command, variables: I) -> &mut Command
where
    I: IntoIterator<Item = (K, V)>,
    K: AsRef<OsStr>,
    V: AsRef<OsStr>,
{
    command.envs(variables)
}

pub fn start_command(command: &mut Command) -> Result<(u32, Receiver<std::io::Result<ExitStatus>>)> {
    command
        .stdin(Stdio::null())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit());
    let mut child = spawn_command(command)?;
    let id = child.id();
    let (sender, receiver) = mpsc::channel();
    thread::spawn(move || {
        let _ = sender.send(child.wait());
    });
    Ok((id, receiver))
}

pub fn exec<I, S>(command: &str, args: I) -> Result<()>
where
    I: IntoIterator<Item = S>,
    S: AsRef<OsStr>,
{
    exec_command(Command::new(command).args(args))
}

pub fn exec_no_args(command: &str) -> Result<()> {
    exec::<_, &str>(command, [])
}

/// Replace the current process with a configured command
pub fn exec_command(command: &mut Command) -> Result<()> {
    let program = command.get_program().to_string_lossy().into_owned();
    Err(command.exec()).with_context(|| format!("execute {program}"))
}

/// Block without a child process and exit with a shell-compatible status on SIGINT or SIGTERM
pub fn sleep_forever() -> Result<()> {
    let signal = ShutdownSignals::new()?.wait()?;
    std::process::exit(128 + signal);
}

pub fn exit_code(result: &Result<ExitStatus>) -> i32 {
    match result {
        Ok(status) => status_code(*status),
        Err(err) => err.downcast_ref::<ChildExit>().map_or(1, |err| status_code(err.0)),
    }
}

pub fn status_code(status: ExitStatus) -> i32 {
    status
        .code()
        .unwrap_or_else(|| status.signal().map_or(1, |signal| 128 + signal))
}

pub fn wait_or_cancel(done: &Receiver<std::io::Result<ExitStatus>>, cancellation: &Cancellation) -> Option<i32> {
    loop {
        if cancellation.is_cancelled() {
            return None;
        }
        match done.recv_timeout(Duration::from_millis(100)) {
            Ok(Ok(status)) => return Some(status_code(status)),
            Ok(Err(_)) | Err(mpsc::RecvTimeoutError::Disconnected) => return Some(1),
            Err(mpsc::RecvTimeoutError::Timeout) => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn configured_environment_is_only_visible_to_the_child() -> Result<()> {
        let name = "HOMELAB_ENTRYPOINT_TEST_CHILD_ENV";
        let original = std::env::var_os(name);
        let mut command = Command::new("sh");
        command.args(["-c", r#"test "$HOMELAB_ENTRYPOINT_TEST_CHILD_ENV" = "child value""#]);

        let (_, done) = start_command(set_env(&mut command, [(name, "child value")]))?;

        assert!(done.recv_timeout(Duration::from_secs(5))??.success());
        assert_eq!(std::env::var_os(name), original);
        Ok(())
    }
}
