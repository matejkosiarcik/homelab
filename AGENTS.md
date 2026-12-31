# Homelab repository instructions

Follow the repository's established coding guidelines, standards, and conventions when making changes.
Follow the repository's `.editorconfig` settings, including file-specific indentation and whitespace rules.
Do not end comments with a period.
When adding an item to an alphabetically sorted list or other sorted collection, insert it in the appropriate position
and preserve the existing alphabetical order.

Use curly braces for control flow, including `if`/`else`, loops, and `try`/`catch`/`finally`.
Put each control-flow condition and its body on separate lines, including for single-statement bodies.
Place `else`, `catch`, and `finally` on the same line as the preceding closing brace.

Usually add an empty line after a complete control-flow block, such as an `if`, loop, or `try`/`catch` block, when
another statement follows.
For multiline arrays, maps, and objects, put each element or entry on its own line.

## Documentation

- In Markdown prose, start a new line after each sentence-ending period.
  Wrap long lines at natural breaks, such as after a colon or semicolon.
- Document the resulting configuration and omit the history of changes that led to it.
- Treat the configuration as the source of truth.
  When changing a stack, update the Description section in its Compose readme in the same change.
  Follow the [PruneMate example](docker-compose/prunemate/README.md) for new stacks.

## Modern, idiomatic changes

- Use current, idiomatic practices for the language or configuration format being edited.
- Fix small, safe legacy or deprecated patterns encountered in the files being changed.
- If modernization would be substantial or could change behavior, do not expand the task silently;
  notify the user and explain the impact.

## Application directories

Each app has multiple types of directories it uses, namely:

- `app-data` contains important service data that must be persisted and backed up regularly.
- `app-logs` contains application service logs that do not need persistence or backups.
- `app-secrets` contains static secrets generated for the application or for other applications it uses, including
  passwords, usernames, API keys, and password hashes.
- `app-runtime` contains service data needed during the application lifecycle that does not need persistence or backups.
  For example, Unix sockets must remain available while the application is running but can be recreated on each build.

## JavaScript and TypeScript

- Keep npm's minimum release age at two days, consistent with Renovate.
- Prefer Node.js built-in APIs or established npm packages over implementing equivalent functionality from scratch.
- Prefer array `includes` over chains of equality or inequality comparisons against the same value.
- Use Axios for API requests in Playwright tests and other Node.js scripts.

## Rust

- Write out simple calls instead of looping over a fixed list of fewer than 10 argument sets.
  Keep loops for dynamic inputs or nontrivial loop bodies.
- In Rust entrypoints, extract file paths into named constants only when the same path is used more than once; keep
  single-use paths inline.

## Build dependencies

- Do not hardcode versions in Dockerfiles or other build scripts.
  Prefer the appropriate language package manager to obtain project dependencies.
- If a project is not available through a package manager, add a gitman dependency and use the cloned repository in the
  Dockerfile to extract the latest available version.
- Prefix Docker Bake component targets and the named build contexts that reference them with `component_`.
- Keep component-specific build inputs in their component directory and reuse shared utilities through named contexts.
- Use the directory containing each Dockerfile as its default build context.
  Use the `shared_utils` named context for `docker-images/.shared/`
  and `repository_root` for other inputs outside the image directory.
- Prefer copying individual files or matching file types with wildcards over copying whole directories.
  For recursive matches, use `COPY --parents` with `**` and a `/./` pivot when needed
  to preserve paths relative to the source directory.
  Verify that the Dockerfile frontend supports the syntax and that patterns select the intended files.
- Add a `.dockerignore` only when the build context needs exclusions, and keep its rules relevant to that context.
- Use `BUILDPLATFORM` for stages that only prepare architecture-independent files or run build-only tools, including
  stages based on `yq`, `jinja`, or `gitman` and stages that modify `user_setup`.
  Keep stages that produce or use target-specific executables on the appropriate platform
  unless they explicitly cross-compile or select target artifacts.
  Do not apply `BUILDPLATFORM` to an `xuz_final` stage.
- Use separate artifact preparation and final stages in component Dockerfiles, copying only the required artifacts into
  the final stage.
- Name component stages for their role, using suffixes such as `_source`, `_version`, `_git`, `_package`, and `_final`.
  Use `_build` only for compiling or transpiling an executable or script, or for writing a configuration file.

## Entrypoints

- Write readable Rust entrypoints under `docker-images/<service>/entrypoint/`.
  Entrypoint conversions do not need to retain the original shell script.
- In Rust, Go, and JavaScript entrypoints, separate startup sections with empty lines.
  Start each section with a short comment explaining its purpose and omit equivalent shell commands.
- Preserve startup behavior, including volume checks, file operations, environment, errors, and process handoff.
- Check that `/homelab/logs/healthcheck` is writable at startup when the container mounts it, including as tmpfs.
- Prefer native Rust code and libraries over external programs when they can preserve the required behavior.
- When a root entrypoint needs to perform work as `homelab`, use the shared helper to run it on a dedicated Linux
  thread instead of invoking `su` or another user-switching utility.
  The environment is shared across threads,
  so set user-specific environment variables explicitly for child processes when needed.
- Reuse shared helpers from `docker-images/.shared/entrypoint-rust-utils/` and add small helpers there when behavior is
  repeated.
  See its `README.md` for usage, reference the shared crate with a local path dependency, and copy both
  crates into the Docker build stage.
- Build a static executable in a dedicated Docker stage for both `linux/amd64` and `linux/arm64/v8`, following the
  existing build and executable validation conventions.
  Account for any runtime commands used by shared helpers.
- Set the entrypoint binary's owner to the container user and its mode to `0100`; use `0111` only if another user needs
  to execute it.
- Do not retain unit tests for entrypoint conversions.
  If temporary unit tests are necessary, run and remove them.
- Prefer `Result<()>` for helpers that perform actions when the caller does not need a value, and attach useful error
  context inside the helper so callers can use `?` directly.
- Use the macro `#[entrypoint]` for wrapping the `main` function.
  See its `README.md` for usage.

## Adding a service

Apply this checklist when adding a new application or completing a partially implemented application.
Inspect comparable services first and follow their current conventions.
Complete only the missing work; do not duplicate existing services, configuration, integrations, or generated assets.

### Image

- Add the application image under `docker-images/<app>/`.
  Put the `Dockerfile` and files used only by that image
  (configuration, entrypoints, and similar assets) together in its directory.
- For split applications, use component directories such as `docker-images/<app>/frontend/Dockerfile` and
  `docker-images/<app>/backend/Dockerfile`.
- Keep the final image as lean as practical.
  Prefer a `scratch` or distroless final stage where compatible, use
  multi-stage builds to prepare/download the application, and copy only the required runtime artifacts into the final
  image.
- Follow existing Dockerfile conventions, especially creating and using the `homelab` user and `/homelab` as the
  image's main directory.
- Configure as much as possible at build time through configuration copied into the image or `ENV` values in the
  Dockerfile.
  For secrets and passwords, use empty placeholders that runtime environment files populate; never bake
  their values into the image.
- Define a container `HEALTHCHECK`, normally by reusing the helper in `docker-images/.components/healthcheck/`.
  Check for and preserve a useful upstream health check when one already exists.
- Dockerfiles must build for both `linux/amd64` and `linux/arm64/v8`.
  Exceptions apply when upstream supports only one architecture, as with `postgis` and `libretranslate`.
- Join multiple commands in Dockerfile `RUN` instructions with `&& \`.
- Use `component_user_setup` for the `homelab` account and extend its account files in a local `user_setup` stage when
  additional users are required.
  Use `component_fs_placeholders` for empty filesystem entries.
- Prepare CA certificates using the appropriate `component_ca_certificates` component and timezone data using the
  `component_tzdata` component or a dedicated stage when different data is required, then copy only the required
  certificate bundle and timezone files into the `prefinal` filesystem.
  Remove the base image's `/usr/share/zoneinfo` in the final stage before copying the prepared `/output/` tree.
- Use a scratch `homelab_dir` stage for `/homelab` directories and the entrypoint, and a scratch `prefinal` stage to
  assemble the container's users, home directory, runtime dependencies, configuration, healthcheck, certificates,
  and timezone files under `/output/`.
  Keep the final image focused on installing runtime packages and necessary
  package-specific adjustments, then copy `/output/` from `prefinal`.

### Shell scripts

- In Dockerfile, shell scripts and other files, use `~` as the separator in `sed` expressions (for example,
  `sed 's~from~to~g'`).
- For command-line tools that need GNU behavior (such as `sed` or `rm`), use `command -v` to check for the separately
  named GNU variant (such as `gsed` or `grm`).
  If found, define a function with the usual tool name that invokes the GNU variant via `command` and forwards `"$@"`.
  Otherwise leave the system tool in place.
- Use the system `base64` directly.
  Pipe encoded output to `tr -d '\n'` rather than using a GNU-specific wrapping flag.

### Compose, networking, and observability

- Add the application's Compose definition under `docker-compose/<app>/` and include `compose.yml`,
  `compose.override-dev.yml`, `compose.override-prod.yml`, and `config.yml`.
  Add a `README.md` with the diagram, upstream references, and any manual setup or operational steps.
- Start services from `docker-compose/.shared/compose.yml` templates whenever possible.
  Preserve their hardening defaults (dropped capabilities, read-only filesystem, no-new-privileges, init,
  and restrictive `tmpfs`), then grant only the writable paths or privileges the application requires.
- Reuse and extend shared services such as Apache and Certificator rather than recreating their responsibilities.
- Prefer local directory bind mounts for application data and logs.
  Store them under `app-<dir>/<service>/<purpose>`
  (for example, `app-data/app/data`, `app-logs/apache/healthcheck`, or `app-runtime/nginx/status-socket`).
- Apply least privilege to capabilities, mounts, and networks.
  Add external network access only when the application needs the internet or another local service.
  Use blackhole DNS for an application that needs IP access but no domain
  resolution; use internal DNS for local-only access without internet.
- In the production Compose override, set the `external-network` bridge driver option
  `com.docker.network.host_ipv4` to `${DOCKER_COMPOSE_NETWORK_IP}`, following `docker-compose/.template/`.
- When a container needs Docker API access, route it through SockGuard and the LinuxServer Socket Proxy; never mount
  the host Docker socket directly into the container.
- Add the appropriate Gatus and Prometheus endpoints, following the patterns used by comparable Compose applications.
  Add applicable Healthchecks integration too.
- Keep the default network disabled (`driver: none`), expose web applications through the shared Apache service instead
  of directly publishing application ports, and declare internal or external networks explicitly when needed.

### User-facing integration and assets

- Add the service to the appropriate Homepage section.
- Determine the icon path used by the application.
  If it has no usable icon, select a suitable icon from `icons/`, add
  it to the favicon build script, and run that script.
- Regardless of the application's own icon, select a suitable `icons/` source for the diagram and Homepage icon sets,
  add it to their build scripts, run the necessary scripts, and use the resulting assets in those integrations.
- Add an application diagram in `docs/diagrams/src/apps/`, following nearby diagram conventions.

### Secrets and tests

- Update the secrets-creation helper for the application section and any secrets needed by consumers such as Prometheus
  and Gatus.
- Never directly edit stored SOPS secret YAML files.
  In the handoff, list the exact secret section and keys the user must add instead.
- Add tests following `tests/projects/tests/` conventions.
  Cover required application endpoints and every exposed port.
  For a UI, test page access; when authentication exists, include both successful and failed login tests.
- Register the deployed service and its instances in `tests/utils/apps.ts` so its tests can use the shared test helpers.

### Deployment instance

- Use `home` as the default site when no site is specified.
- Do not connect to, deploy to, restart, or otherwise modify the running physical servers (Odroids and Raspberry Pis).
- Add a server-specific application directory at `sites/<site>/servers/<server>/docker-apps/<instance>/` only when the
  user explicitly requests deployment on that named server.
  The shared `sites/<site>/servers/<server>/docker-apps/Taskfile.yml` imports `utils/app-helpers/Taskfile.yml`.
  Do not add an app-level Taskfile.
  Include `config/config.yml` with the instance's type or variant when needed.
  One deployment instance maps to one `docker-compose` stack.
- For a requested deployment instance, determine the highest IP already used in that server's
  `docker-apps/*/config/config.yml` files and assign the next IP address.
  Preserve the default domain unless a domain override is requested.
