# Go entrypoint helpers

Each entrypoint has its own Go module and references this module using a local `replace` directive. Copy both modules
into the Docker build stage with their relative paths intact, as in `docker-images/crossroad/app/Dockerfile`.
For entrypoints with external module requirements, use the Debian Go builder with `retry`, `musl-tools` and
`CC=musl-gcc`. Keep `CGO_ENABLED=0` and run `retry --times=3 -- go mod download` after any local `replace` updates
in a separate step before compilation. Use the same `homelab_go_gomodcache` mount for both steps, as in
`docker-images/wayvnc/app/Dockerfile`.

- `logging.Info(message)` and `logging.Error(message)` write UTC timestamps, levels, and messages to stderr. Each line
  of a multiline message gets the same timestamp and level.
- `volume.CheckWritableDirectory(path)`, `volume.CheckReadOnlyDirectory(path)`, `volume.CheckWritableFile(path)`, and
  `volume.CheckReadOnlyFile(path)` check the effective user's access. Directory checks create and remove a temporary
  directory; file checks open the file for appending without writing. As with the shell helper, a failed write probe
  counts as read-only, even if it failed for a reason other than permissions.
- `volume.CheckWritableDirectories(paths...)`, `volume.CheckReadonlyDirectories(paths...)`,
  `volume.CheckWritableFiles(paths...)`, and `volume.CheckReadOnlyFiles(paths...)` apply the corresponding checks to
  each path and stop at the first error.
- `files.CopyDirectoryContents(source, destination)` creates the destination and copies regular files, directories,
  hidden files, and symlinks. It returns an error for other file types.
- `files.CopyFile(source, destination)` copies a regular file, following symbolic links.
- `files.WriteFileWithMode(path, data, mode)` writes a file and sets its mode, including when it already exists or the
  process has a restrictive umask.
- `files.LinkFile(source, destination)` creates or replaces a symbolic link. If the destination is a directory, the
  link is created inside it using the source's basename.
- `fswatch.New(path, events, recursive)` monitors a Linux directory for the requested event types, optionally
  including subdirectories. Call `Watch` with a callback to process changes and `Close` to stop it.
- `envsubst.RenderFile(source, destination)` expands environment variables using the same strict `-no-digit`,
  `-no-unset`, and `-no-empty` rules as the existing shell entrypoints and reports the source and destination on error.
- `credentials.RunAsHomelab(func() error)` temporarily switches the Linux process's effective UID, effective GID,
  supplementary groups, and `su`-style user environment to `homelab`, then restores the original values even on error.
  Build with `CGO_ENABLED=0`, start as root with `SETUID` and `SETGID` capabilities, and stop startup if restoration
  fails. The change affects all Go threads and the process environment: do not call it concurrently or recursively,
  and do not perform concurrent work that depends on root privileges or the original environment. The real and saved
  IDs are retained so root can be restored; do not treat the callback as a security boundary or use it to start a
  persistent child that must have fully dropped root credentials.
- `httpcheck.NewClient(timeout, skipTLSVerification)` creates a client that uses the environment's proxy settings and
  does not follow redirects. TLS verification is skipped only when explicitly requested.
- `httpcheck.Check(client, request)` executes an HTTP request, rejects status codes of 400 or higher, and consumes the
  response body. Configure authentication, timeouts, redirects, and TLS on the request or client as needed.
- `endpoint.TCPAddress(url, secureScheme, defaultPort, securePort)` extracts the host and port for a TCP readiness
  probe without including URL credentials, using the supplied default ports when the URL omits one.
- `healthcheck.Check(ctx, endpoints...)` runs the existing healthcheck executable for endpoints requiring its
  database, TLS, or other specialized checks. Output is suppressed, and the executable must be present in the final image.
- `healthcheck.Until(timeout, endpoints...)` checks immediately and retries every second until success or the
  timeout. It stops an active check and returns an error on timeout.
- `process.Run(command, args...)` runs a child with inherited stdin, stdout, and stderr. For a command with custom
  settings such as its working directory or environment, use `process.RunCommand(command)` with an `*exec.Cmd`.
- `process.Start(command, args...)` starts a child with inherited stdout and stderr and returns its completion channel.
- `process.Exec(command, args...)` searches `PATH` when needed and replaces the current process with the command,
  preserving the environment.
- `process.ExitCode(err)` returns a child process's exit status, including shell-style statuses for signals.
- `wait.Until(ctx, interval, check)` calls the readiness check immediately, retries at the given interval, and returns
  when it succeeds or the context ends. Create a context with a timeout and ensure the check respects it; the context
  cannot interrupt a check that ignores cancellation. The returned error includes the last check error on cancellation.

Keep service-specific paths, timeouts, log messages, and startup sequences in the corresponding entrypoint.
Log `Starting <service>` after prerequisite checks and immediately before launching the service or setup command.
