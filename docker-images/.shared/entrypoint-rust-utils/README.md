# Rust entrypoint helpers

This crate provides shared entrypoint helpers. Add it as a path dependency and copy it into the build stage alongside
each Rust entrypoint:

```toml
[dependencies]
entrypoint-utils = { path = "../../../.shared/entrypoint-rust-utils" }
```

Adjust the relative path for the entrypoint. The helpers use `anyhow::Result` for errors and standard Rust types for
paths, durations, commands, and callbacks. Prefer `Result<()>` for helpers that perform an action without producing a
needed value, and attach useful error context inside the helper so callers can use `?` directly. `credentials` and
`fswatch` are available on Linux only. The HTTP client
uses Rustls and native CA certificates; the final image needs the appropriate certificate bundle. The shared `macros`
crate must also be copied with the utility crate when building an entrypoint.

Use the prelude and `#[entrypoint]` on a synchronous, zero-argument `main` returning `Result<()>`. The macro logs any
propagated error and its causes, then exits with status 1. Applications can still explicitly exit with a different status
when required by their startup behavior:

```rust
use entrypoint_utils::prelude::*;

#[entrypoint]
fn main() -> Result<()> {
    Log.info("Starting application");
    let _settings = std::fs::read_to_string("/config/settings.json")
        .context("Failed to load configuration")?;
    Ok(())
}
```

- `config::check_cbor`, `check_env`, `check_json`, `check_json5`, `check_toml`, `check_xml`, and `check_yaml` check that
  a file can be read and parsed in the named format.
  These checks validate syntax, not application-specific settings.
  `check_env` uses dotenv syntax without changing the environment, `check_cbor` accepts one value, `check_yaml` accepts
  multiple documents, and `check_xml` accepts UTF-8 XML without DTDs
- `config::check_directory` applies a supplied check to matching filename extensions in one directory
- `logging::trace`, `debug`, `info`, `warn`, and `error` use the `log` facade and initialize `env_logger` on first use
  unless another logger is already installed. Output goes to stderr and `/homelab/logs/entrypoint/log.txt` with UTC
  timestamps and one prefix per line. The file is created or truncated at initialization; if it cannot be opened, a
  message is written to stderr and logging continues there. The default level is `info`; set `RUST_LOG` to control
  levels and module filters. Set `LOGFILE` before logging starts to override the file path; it is created or truncated
  and its parent directory must already exist. The `#[entrypoint]` macro initializes logging before running `main`; otherwise call
  `logging::init` first when using the `log` macros directly
- `volume::check_directory` checks that a path resolves to a directory without probing write access
- `volume::check_writable_directory`, `check_readonly_directory`, `check_writable_file`, and `check_readonly_file`
  probe access as the effective user. The corresponding plural functions check each path in order. A failed write probe
  counts as read-only, even when the error is unrelated to permissions. `volume::check_readonly_files_recursive` checks
  regular files in a tree without following symlinks, and returns a contextual error if no regular files are found or
  a file check fails
- `files::touch_files(paths)` creates missing files or updates access and modification times without opening existing
  paths, including Unix sockets.
  `files::touch_files_with_mode(paths, mode)` also sets the exact mode of new and existing files, regardless of the
  umask. Parent directories must already exist, and failures include the affected path
- `files::temporary_directory(prefix)` creates a temporary directory in the operating system's default temporary
  location; `temporary_directory_in(directory, prefix)` uses a specified parent. Both are removed on drop. Use their
  `path()` method to access them or `close()` to remove them explicitly and report errors
- `log_forwarder::forward` copies raw bytes from the start of a source file to an append-only destination, follows
  source and destination rotation, handles truncation, and retries filesystem errors until cancelled. Polling can miss
  a truncation and regrowth between checks; initialize an empty source if historical lines should not be copied
- Prefer `environment::get` for required, non-empty UTF-8 values and `get_or_default` for text settings that have
  a fallback when unset or empty. Reserve `get_os` and `get_os_or_default` for values that must preserve raw bytes,
  such as paths or keys used as binary input. `get_os` accepts an empty value, and `get_os_or_default` uses the
  fallback when unset or empty. `check` and `check_os` require non-empty values without returning them; only
  `check` requires UTF-8. `check_multiple` applies `check` to each name in order
- `base64::encode` and `base64::decode` use standard base64 and accept strings or byte slices
- `certificate::fingerprint(certificate_path, key_path)` validates a PEM certificate and private key pair and returns
  their concatenated file contents for change detection; the returned bytes include the private key
- `duration::parse` parses a `sleep`-style duration. A bare number means seconds and a `d` suffix means days;
  otherwise it accepts Go `time.ParseDuration` syntax, such as `1.5h` or `1m30s`. Negative and overflowing durations
  are rejected, except for zero. Handle special values such as `infinity` in the entrypoint
- `docker::check_container_running` succeeds when `docker ps` finds a running container with exactly the given name.
  It takes a `wait::Cancellation` and kills `docker` when cancelled, so it composes with `wait::until`
- `files::copy_directory_contents` copies directory contents, including hidden files and symlinks, and rejects other
  special files. `copy_file` follows symlinks and requires a regular source file. `write_file_with_mode` sets the
  requested mode even for an existing file or with a restrictive umask. `replace_file_atomic` replaces an existing
  regular file via a temporary file in the same directory, retaining its permissions; it rejects symlinks. `set_mode`
  sets the exact mode of an existing path, and `create_directory_with_mode` creates a single directory (like `mkdir -m`)
  with an exact mode. `link_file` creates or replaces a symlink and accepts a directory destination
- `status::starting` and `status::started` write the healthcheck status file `/homelab/tmpfs/status.txt` with mode
  `0644`
- `fswatch::Watcher::new` watches a Linux directory and optionally its descendants. `watch` delivers selected events
  to a callback; `close` wakes and stops an active watch. Share the watcher with `Arc` when closing it from another
  thread
- `envsubst::render_file` uses `shellexpand` to expand UTF-8 templates against a snapshot of the environment. Unset
  and empty variables produce errors, `$1` and `${1}` remain unchanged, and `${NAME:-default}` supplies a literal
  default for an unset or empty variable. It reports only the first lookup error, leaves unmatched
  braces untouched, and does not implement `${NAME-default}`, `${NAME:=default}`, `${NAME:+value}`, or expansion inside
  default values. Environment values must be UTF-8. `render_file_with_env` adds or overrides variables for a single
  render without changing the process environment. The helpers write into a temporary directory beside the destination
  and atomically replace it only after a successful write, so the source and destination may be the same file.
  `render_file_with_mode` sets the exact mode before replacement
- `su::run_as_homelab` runs a callback on a dedicated Linux thread and joins it; `su::spawn_as_homelab` returns a join
  handle for long-running work after checking that the thread switched credentials. Both permanently change that
  thread's real, effective, and saved UID and GID and supplementary groups using Linux syscalls, without changing
  other threads. Start as root with `SETUID` and `SETGID`. The process environment is shared and remains unchanged;
  explicitly configure user-specific environment variables on child commands when needed. This is not a security
  boundary against code that can access the process's shared memory
- `httpcheck::new_client` creates a blocking client using proxy settings from the environment, with redirects disabled
  and optional TLS verification. `check` rejects HTTP status codes of 400 or greater and consumes successful responses
- `endpoint::tcp_address` extracts the host and port for a TCP readiness probe without exposing URL credentials
- `healthcheck::check` runs the existing `healthcheck` executable for specialized endpoints with output suppressed.
  `healthcheck::until(timeout, endpoints)` checks immediately and retries every second until success or the
  timeout. It stops an active check and returns an error on timeout, so `?` in an `#[entrypoint]` function logs the
  error and exits with status 1. Use `healthcheck::until_with_env` to provide variables to the healthcheck child only.
  The executable must be present in the final image
- Use `thread::Group::default()` to wait for independent startup dependencies concurrently. Each
  `threads.launch("dependency", || { ... })` starts a named worker immediately. Give each dependency its own probe and
  timeout, and log when its wait starts and when it succeeds. Call `threads.join()?` before starting the application;
  it waits for every worker and reports failures by dependency name
- `process::run` and `run_command` inherit standard streams and report unsuccessful child exits as errors;
  `process::exit_code` extracts the shell-compatible status from the result. `process::run_check_exit` runs with no stdin
  and inherited output, exits with the child's status on failure, and returns spawn or wait errors to the caller.
  `process::run_command_check_exit` does the same for a configured command without changing its standard streams.
  `process::exit_on_failure` exits with a nonzero status code and returns successfully for zero.
  `process::start` returns a child PID and a
  channel containing its completion status; `process::status_code` converts that status, including signals.
  `process::set_env` sets variables on a `Command` without modifying the parent environment. Use `process::start_command`
  to start a configured command, or `process::spawn_command` to retain the child handle and configured streams.
  `process::exec` and `process::exec_command` replace the current process, with `exec_command` accepting a configured
  command.
  `process::wait_or_cancel` waits for a started child's status or cancellation; it does not stop the child.
  `process::sleep_forever` keeps the entrypoint idle without launching a child and exits with `128 + signal`
  on SIGINT or SIGTERM
- `signals::Termination::new` registers a SIGTERM handler and starts a worker that cancels its shared token on signal.
  Use `TerminationRegistration::new` followed by `start` when signal registration must precede environment changes or
  other work that must finish before starting a thread. Dropping `Termination` closes and joins the worker.
  `ShutdownSignals` polls for SIGINT and SIGTERM; `signal_child` forwards either signal to a child. `ChildSignals`
  waits for a child without polling while forwarding SIGINT and SIGTERM; register it before spawning the child.
  `send_signal` sends a `ChildSignal` to an unreaped child, ignoring ESRCH if it has exited.
  `ignore_hangup` configures a child to ignore SIGHUP
- Use `supervisor::Supervisor::new(false)?` for sequential startup of multiple required processes. Pass `true` to
  enable Linux child subreaping; this process-wide setting requires running the supervisor on the main thread. Each
  `start_process(&mut command)?` starts a process immediately and treats any exit, including a successful exit, as
  a failure. `start_main(&mut command)?` starts a main process whose exit status becomes the supervisor's result.
  `start_main_forwarding(&mut command)?` additionally forwards SIGHUP, SIGQUIT, SIGUSR1, SIGUSR2, and SIGWINCH
  to the main process while it is running.
  `start_managed_main(&mut command, shutdown)?` also configures a `MainShutdown` action and returns a
  `MainControl` for worker signal requests. Start finite or continuous workers individually with `spawn_worker`
  or `spawn_worker_as_homelab`. `wait_for(callback)?` runs a cancellable check while monitoring processes,
  workers, and signals. It returns `false` if the main process exits or shutdown is requested, in which case return
  `supervisor.shutdown_code()` without starting more processes. `run_forever()?` monitors the processes and workers
  until the main process exits or a signal arrives, and returns the shell-compatible status. Dropping the supervisor
  forwards the shutdown signal, or SIGTERM on failure, and reaps its children with a shared ten-second deadline.
  Managed workers are cancelled before the main process shutdown action runs. Readiness callbacks should observe
  cancellation promptly. Drop the supervisor before calling `process::exit_on_failure`, which exits immediately on
  a nonzero status
- Use `supervisor::Supervisor::default().run(&mut command, |supervisor| { ... })` to launch a main process and then
  start its worker threads from the callback. `spawn_worker` takes a name, a `WorkerLifetime`, and a function that
  receives the shared cancellation token. A `Finite` worker may return `Ok(())`. A `Continuous` worker returning
  successfully while the main process is running is a failure. Either kind of worker fails the run if it panics or
  returns an error during supervision. On Linux, `spawn_worker_as_homelab` also switches the worker's credentials.
  Both methods can start workers before `run` when they are needed during preparation. Use `add_companion` for a
  child command that must keep running after an optional startup delay. `run_when_ready(command, callback)` starts
  companions while a cancellable readiness callback runs, then launches the main command on success.
  `run_workers(callback)` supervises workers without a fixed main process, returning successfully on shutdown.
  `run_managed` accepts a `MainShutdown::Signal` or `MainShutdown::Command` and passes a `MainControl` to its
  worker setup callback. A worker can call `control.signal(signal, cancellation)` to request a signal while the
  supervisor owns the child. Managed workers are cancelled before the shutdown action runs. A failed shutdown action
  is logged and falls back to SIGTERM, and the same ten-second deadline covers the shutdown command and child cleanup.
  The supervisor forwards SIGINT and SIGTERM to its children and sends SIGTERM on internal shutdown. It reaps children
  and kills those that exceed a shared ten-second shutdown deadline. Workers should observe cancellation promptly and
  return successfully when stopped. Other workers are cancelled after children stop, and any still running at the deadline are
  detached so they cannot hold up entrypoint exit. `run` returns the main child's shell-compatible exit code or a
  supervision error. Use `process::exit_on_failure` to propagate a nonzero exit code
- `wait::until` performs an immediate check, then retries at the requested interval until success or cancellation,
  returning the successful check's value. Use
  `wait::Cancellation::new` or `with_timeout`, and pass a clone to another thread to cancel it. A callback must observe
  cancellation itself; the helper cannot interrupt a callback that ignores it. The error includes the last check error.
  `Cancellation::timeout` creates a view with a deadline that shares cancellation with its parent without cancelling the
  parent when the deadline expires. `wait::until_exists` waits for a path to exist, checking every second.
  `wait::exit_on_timeout` returns the successful value or logs `Timeout error: <message>` and exits with status 124,
  like `timeout`, when a wait failed

Keep service-specific paths, timeouts, log messages, and startup sequences in the corresponding entrypoint.
Log `Starting <service>` after prerequisite checks and immediately before launching the service or setup command.

## Cron jobs

Use `cron::main` as the executable's main routine, passing a `Send + 'static` callback returning `anyhow::Result<()>`:

```rust
fn main() {
    entrypoint_utils::cron::main(|| {
        // Run the job
        Ok(())
    });
}
```

The wrapper uses the same `CRON`, `HOMELAB_ENV`, `HOMELAB_HEALTHCHECK_URL` and `HOMELAB_CRON_TIMEOUT`
environment variables, task log directory, and lock directory as `cron-wrapper.sh`. It captures process stdout and
stderr, so it must run before starting other threads or initializing loggers that retain a stderr handle. The callback
returns status 0 on success and 1 on error or panic; a timeout returns 124. A zero timeout disables the deadline.
The wrapper exits the process after reporting the result. Rust cannot forcibly stop a thread: after a timeout the job
may continue while the completion signal is sent, and its destructors are not guaranteed to run. Child processes started
by the callback are not terminated automatically. This differs from the shell wrapper's `timeout` command. The wrapper
is Unix-only and is intended for a dedicated cron executable, not an entrypoint that continues running afterward.
