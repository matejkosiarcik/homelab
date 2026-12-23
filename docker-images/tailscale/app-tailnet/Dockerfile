# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Build tools ###

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS envsubst_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_envsubst_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_envsubst_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./docker-images/.shared/dependencies/envsubst/go.mod /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    retry --times=3 -- go mod download
# hadolint ignore=DL3062 # False positive - a specific version is used
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    envsubst_version="$(awk '/github.com\/a8m\/envsubst/ {print $NF; exit}' '/workdir/go.mod')" && \
    test -n "${envsubst_version}" && \
    CGO_ENABLED='0' GOOS='linux' go install -ldflags='-s -w -buildid=' -installsuffix cgo -buildvcs=false -trimpath "github.com/a8m/envsubst/cmd/envsubst@${envsubst_version}" && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/go/bin/envsubst' && \
    mkdir -p '/output' && \
    mv '/go/bin/envsubst' '/output/envsubst' && \
    chmod 0111 '/output/envsubst'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/envsubst'

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS user_setup
USER root
WORKDIR /workdir
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### Empty directory ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d'

### Dependencies ###

FROM rust:1.95-slim@sha256:e14e87345b4d5964ddcc3491d27ee046a0f23820f340c3c1e24da6880141f7c0 AS entrypoint_rust_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        build-essential cmake file musl-tools perl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    rustup target add "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/.shared/entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/tailscale/app-tailnet/entrypoint/Cargo.toml ./docker-images/tailscale/app-tailnet/entrypoint/Cargo.lock /workdir/tailscale/app-tailnet/entrypoint/
WORKDIR /workdir/tailscale/app-tailnet/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/tailscale/app-tailnet/entrypoint/main.rs ./docker-images/tailscale/app-tailnet/entrypoint/utils.rs /workdir/tailscale/app-tailnet/entrypoint/
ENV CARGO_PROFILE_RELEASE_CODEGEN_UNITS="1" \
    CARGO_PROFILE_RELEASE_LTO="fat" \
    CARGO_PROFILE_RELEASE_OPT_LEVEL="3" \
    CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc" \
    CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc"
RUN target="$(uname -m)-unknown-linux-musl" && \
    CC='musl-gcc' RUSTFLAGS='-C target-feature=+crt-static' cargo build --locked --offline --release --target "${target}" && \
    mkdir -p '/output' && \
    cp "./target/${target}/release/entrypoint" '/output/entrypoint' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS entrypoint_go_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN apk add --no-cache grep binutils file
COPY ./docker-images/.shared/entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/tailscale/app-tailnet/entrypoint/main.go ./docker-images/tailscale/app-tailnet/entrypoint/go.mod ./docker-images/tailscale/app-tailnet/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS healthcheck_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_healthcheck_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_healthcheck_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./docker-images/.shared/healthcheck/main.go ./docker-images/.shared/healthcheck/go.mod ./docker-images/.shared/healthcheck/go.sum /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    retry --times=3 -- go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/healthcheck' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/healthcheck' && \
    chmod 0111 '/output/healthcheck'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/healthcheck'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_ca_certificates
USER root
WORKDIR /workdir
RUN apk add --no-cache ca-certificates && \
    mkdir -p '/output/etc/ssl/certs' && \
    cp -a '/etc/ssl/certs/ca-certificates.crt' '/output/etc/ssl/certs/'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

### Tailscale app ###

FROM tailscale/tailscale:latest@sha256:72c1e19e0aedca96b8533bbb0b4368564410ff20b17e53b804eb6c1f04a31be4 AS tailscale_base
USER root
WORKDIR /workdir

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS tailscale_config
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_tailscale_config_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_tailscale_config_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        jq >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ARG HOMELAB_BUILD_ENV=dev
COPY --from=tailscale_base /usr/local/bin/tailscale /usr/local/bin/tailscale
COPY --from=envsubst_build --chmod=0111 /output/envsubst /usr/local/bin/envsubst
COPY ./docker-images/tailscale/app-tailnet/tailscaled.json /workdir/tailscaled.json
RUN case "${HOMELAB_BUILD_ENV}" in \
        dev) HOMELAB_TAILSCALE_HOSTNAME='home-tailnet-dev' ;; \
        prod) HOMELAB_TAILSCALE_HOSTNAME='home-tailnet' ;; \
        *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;; \
    esac && \
    export HOMELAB_TAILSCALE_HOSTNAME && \
    capability="$(tailscale version --json | jq -er '.cap | select(type == "number" and . > 0 and floor == .)')" && \
    test -n "${capability}" && \
    mkdir --parents '/output/homelab/config' && \
    envsubst -no-digit -no-unset -no-empty -i '/workdir/tailscaled.json' -o "/output/homelab/config/cap-${capability}.hujson" && \
    chmod 0444 "/output/homelab/config/cap-${capability}.hujson"

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS tailscale_binaries
USER root
WORKDIR /workdir
RUN apk add --no-cache grep binutils file
COPY --from=tailscale_base /usr/local/bin/containerboot /usr/local/bin/tailscale /usr/local/bin/tailscaled /output/
RUN find '/output' -type f -exec strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' {} \; && \
    find '/output' -type f -exec chmod 0111 {} \;
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN find '/output' -type f \( -exec sh '/workdir/validate-executable.sh' {} \; -o -exec false {} + \)

FROM tailscale_base AS tailscale_runtime
USER root
WORKDIR /workdir
RUN apk add --no-cache bash
SHELL [ "/bin/bash", "-eufo", "pipefail", "-c" ]
RUN mkdir -p '/output/run' '/output/var/lib' && \
    for package in alpine-release iputils-ping musl libcap2; do \
        apk --repositories-file /dev/null info -L "${package}" | sed '1d; /^$/d' >>'/workdir/runtime-files' || exit 1; \
    done && \
    tar -cf - -C / -T '/workdir/runtime-files' | tar -xf - -C '/output' && \
    cp -a '/etc/nsswitch.conf' '/etc/protocols' '/etc/services' '/output/etc/' && \
    chmod 0111 '/output/bin/ping' && \
    ln -s '/run' '/output/var/run'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/entrypoint

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=package_ca_certificates --chown=0:0 /output/etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/local/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --from=tailscale_config --chown=0:0 /output/homelab/config/ /output/homelab/config/
COPY --from=tailscale_binaries --chown=0:0 --chmod=0111 /output/ /output/usr/local/bin/
COPY --from=tailscale_runtime --chown=0:0 /output/ /output/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/var/lib/tailscale/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="app-tailnet" \
    HOMELAB_CONTAINER_VARIANT="default" \
    TS_ENABLE_HEALTH_CHECK="true" \
    TS_ENABLE_METRICS="true" \
    TS_EXPERIMENTAL_VERSIONED_CONFIG_DIR="/homelab/config" \
    TS_LOCAL_ADDR_PORT="0.0.0.0:9002" \
    TS_SOCKET="/homelab/socket/tailscaled.sock" \
    TS_STATE_DIR="/var/lib/tailscale" \
    TS_USERSPACE="true" \
    TZ="UTC"
ARG HOMELAB_APP_FULLNAME="placeholder" \
    HOMELAB_APP_SHORTNAME="placeholder" \
    LABEL_REVISION="unknown"
LABEL dev.dozzle.icon="none" \
    org.opencontainers.image.authors="Matej Kosiarcik" \
    org.opencontainers.image.description="${HOMELAB_APP_FULLNAME}" \
    org.opencontainers.image.documentation="https://github.com/matejkosiarcik/homelab/blob/main/docker-compose/tailscale/README.md" \
    org.opencontainers.image.licenses="BSD-3-Clause" \
    org.opencontainers.image.revision="${LABEL_REVISION}" \
    org.opencontainers.image.source="https://github.com/matejkosiarcik/homelab" \
    org.opencontainers.image.title="${HOMELAB_APP_SHORTNAME}" \
    org.opencontainers.image.vendor="Matej Kosiarcik" \
    org.opencontainers.image.version="1.0.0"
USER homelab:homelab
HEALTHCHECK --interval=10s --start-period=60s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:9002/healthz'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
