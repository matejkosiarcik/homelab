# Build components

Each component has its own build context and inputs under this directory and is defined in `docker-bake.hcl`.
Components can use named contexts for shared files outside their directory.
Application builds use a `target:` named context to consume the component output without publishing a separate image.

The repository's application and image build helpers load the component Bake file automatically.
The shared Compose template and image build helper supply the common component contexts to all images.
Compose services declare fixed-amd64 components only when needed.
The standalone image builder supplies both fixed-amd64 component contexts to every image.

Compiled artifacts use reduced optimization in development and the existing optimized settings in production.
Standalone Bake and image builds default to development; set `DOCKER_COMPOSE_ENV=prod` for production optimization.
To inspect a component from the repository root, run:

```sh
HOMELAB_REPO_ROOT="$PWD" docker buildx bake \
  --file docker-images/.components/docker-bake.hcl \
  --print component_healthcheck
```

The healthcheck component provides `/output/healthcheck` for the target platform.
It uses the shared executable validation script from `docker-images/.shared/build-utils/`.
The `component_healthcheck_amd64` context
supplies the amd64 executable to images that require it regardless of the build platform.

The stunnel component provides a validated static PIE executable at `/output/stunnel` for the target platform.
Each consuming image supplies its own tunnel configuration.

The timezone-data component provides the selected zoneinfo files under `/output/usr/share/zoneinfo/`.

The filesystem placeholders component provides `/output/empty.d/` and
`/output/empty.txt` for creating empty directories and files in images.

The BusyBox component provides a stripped musl executable at
`/output/bin/busybox`, with an amd64 variant for images that require it.

The error pages component builds the shared Apache and Nginx error pages under
`/output/dist/out/` using the shared HTML error templates.

The Rust entrypoint component precompiles `entrypoint-utils`, its procedural macros and their dependencies
for each target platform using the shared Cargo manifest and lockfile.
Development and production entrypoints use Cargo's release profile with incremental compilation,
eight codegen units, optimization level zero and LTO disabled.
The builder applies the same settings to Cargo's dev profile and links musl executables with mold.
Copy the service's Rust sources into `/workdir/build/service/entrypoint/` and run `sh /workdir/compile.sh`
to produce the validated `/output/entrypoint`.
Mount a separate cache for each binary at `/incremental` so Cargo can reuse local edits
while the precompiled dependencies remain visible under `/target`.
See the Gatus Dockerfile for the expected paths.

The user setup component provides `/etc/passwd`, `/etc/group`, and `/etc/shadow` with the `homelab` account.
Bake reads `DOCKER_COMPOSE_UID` and `DOCKER_COMPOSE_GID` for its IDs, defaulting both to 1000.
Images that need additional accounts can extend those files in their own user setup stages.
The component also provides `/output/shadow-original` for stages that
must add accounts before converting and locking passwords.

The Python component provides the build-platform interpreter under `/runtime/python/<version>/`,
with a `current` symlink to the pinned version.
Its Python version is pinned in `python/.python-version`.

The Gitman component provides the interpreter and build-platform dependencies under
`/runtime/python/` and `/output/python-vendor/` and is also used by the cURL component, which provides `/output/curl`.

The nginxfmt component provides a runnable build-platform formatting environment
for image-specific nginx configurations, using the shared Python runtime.

The Git and npm config components provide `/output/.gitconfig` and `/output/.npmrc`.
The Supercronic component uses Gitman and Git config and provides `/output/supercronic`.

The CA certificate component provides the Debian certificate bundle at `/output/etc/ssl/certs/ca-certificates.crt`.

The yq and Jinja components provide runnable Python and jq environments for configuration stages.
The envsubst component provides `/output/envsubst`.
