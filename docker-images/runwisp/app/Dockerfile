# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### BusyBox, empty directory, and empty file ###

# TODO: Remove the need for busybox in this Dockerfile at all
FROM busybox:1.38.0-musl@sha256:d08c8fa1bd2ff48a2e28bab531d5076edf66eed42730a526557206210ebe529c AS busybox_source
USER root
WORKDIR /workdir
RUN mkdir -p '/output/bin' && \
    cp -a '/bin/busybox' '/bin/sh' '/bin/mktemp' '/bin/rm' '/output/bin/' && \
    find '/output/bin' -type f -exec chmod 0111 {} \;

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS busybox
USER root
WORKDIR /workdir
RUN apk add --no-cache --no-progress grep file binutils
COPY --from=busybox_source /output/bin/ /output/bin/
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN for executable in /output/bin/*; do \
        if [ -f "${executable}" ] && [ ! -L "${executable}" ]; then \
            strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' "${executable}" && \
            sh '/workdir/validate-executable.sh' "${executable}" || exit 1; \
        fi; \
    done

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
COPY ./docker-images/runwisp/app/entrypoint/Cargo.toml ./docker-images/runwisp/app/entrypoint/Cargo.lock /workdir/runwisp/app/entrypoint/
WORKDIR /workdir/runwisp/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/runwisp/app/entrypoint/main.rs ./docker-images/runwisp/app/entrypoint/utils.rs /workdir/runwisp/app/entrypoint/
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

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS entrypoint_go_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./docker-images/.shared/entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/runwisp/app/entrypoint/main.go ./docker-images/runwisp/app/entrypoint/go.mod ./docker-images/runwisp/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    retry --times=3 -- go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM docker:29.10.2@sha256:2e5afaf0dca61bfd7da2939d4d446772b9fdcd2f9da0d18a4613d4a454dfb30c AS docker_cli_source
USER root
WORKDIR /workdir

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS docker_cli
USER root
WORKDIR /workdir
RUN apk add --no-cache grep binutils file
COPY --from=docker_cli_source /usr/local/bin/docker /output/docker
RUN strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/docker' && \
    chmod 0111 '/output/docker'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/docker'

### App config ###

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS config
USER root
WORKDIR /workdir
COPY --from=component_envsubst --chmod=0111 /output/envsubst /usr/bin/
ARG HOMELAB_APP_EXTERNAL_URL="https://placeholder.matejhome.com" \
    HOMELAB_APP_SHORTNAME="placeholder" \
    HOMELAB_APP_TYPE="placeholder"
COPY ./docker-images/runwisp/app/config/${HOMELAB_APP_TYPE}.toml /workdir/input/runwisp.toml
# hadolint ignore=SC2016
RUN mkdir --parents '/workdir/config' && \
    RUNWISP_API_TOKEN='${RUNWISP_API_TOKEN}' \
    RUNWISP_VIEWER_API_TOKEN='${RUNWISP_VIEWER_API_TOKEN}' \
        envsubst -no-digit -no-unset -no-empty -i '/workdir/input/runwisp.toml' -o '/workdir/config/runwisp.toml' && \
    mkdir --parents '/output/config' && \
    cp --archive '/workdir/config/runwisp.toml' '/output/config/runwisp.toml'

### App ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS runwisp_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_runwisp_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_runwisp_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/runwisp/app/gitman.yml /workdir/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet && \
    find '.' -type d -name '.git' -prune -exec rm --recursive --force {} \; && \
    mkdir --parents '/output' && \
    mv '/workdir/gitman-repositories' '/output/gitman-repositories'

FROM --platform=$BUILDPLATFORM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS runwisp_build_tweak_paths
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_runwisp_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_runwisp_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        file libdigest-sha-perl moreutils >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=runwisp_gitman /output/gitman-repositories/runwisp/ ./runwisp/
COPY ./docker-images/runwisp/app/tweak-paths.sh /workdir/
WORKDIR /workdir/runwisp
RUN sh '/workdir/tweak-paths.sh' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/runwisp' '/output/'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS runwisp_frontend_install_inputs
USER root
WORKDIR /workdir
SHELL [ "/bin/bash", "-eufo", "pipefail", "-c" ]
COPY --from=runwisp_build_tweak_paths /output/runwisp/ /workdir/source/
RUN test -d '/workdir/source/apps' && \
    test -d '/workdir/source/packages' && \
    find -L '/workdir/source/apps' '/workdir/source/packages' -mindepth 2 -maxdepth 2 -type f -name 'package.json' | while IFS= read -r file; do \
        target="/output/runwisp/${file#/workdir/source/}" && \
        mkdir --parents "$(dirname "${target}")" && \
        cp "${file}" "${target}" || exit 1 && \
    true; done && \
    cp '/workdir/source/apps/ui/svelte.config.js' '/workdir/source/apps/ui/tsconfig.json' '/output/runwisp/apps/ui/'
COPY --from=runwisp_build_tweak_paths /output/runwisp/package.json /output/runwisp/bun.lock /output/runwisp/bunfig.toml /output/runwisp/

FROM oven/bun:1.5.0-debian@sha256:5093ee12bc622d7a9bff71ead39a6f248e68d4161646ed6a208daa9464464709 AS runwisp_build_frontend
USER root
WORKDIR /workdir
ARG TARGETARCH
COPY --from=runwisp_frontend_install_inputs /output/runwisp/ ./runwisp/
WORKDIR /workdir/runwisp
RUN --mount=type=cache,target=/root/.bun/install/cache,sharing=shared,id=homelab_runwisp_buncache_${TARGETARCH} \
    bun install --frozen-lockfile
COPY --from=runwisp_build_tweak_paths /output/runwisp/ ./
WORKDIR /workdir/runwisp/apps/ui
RUN bunx --bun vite build && \
    mkdir -p '/output' && \
    cp -a '/workdir/runwisp/apps/ui/build' '/output/'

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS runwisp_build_backend
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_runwisp_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_runwisp_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=runwisp_build_tweak_paths /output/runwisp/ ./runwisp/
COPY --from=runwisp_build_frontend /output/build/ ./runwisp/apps/runwisp/internal/ui/dist/
COPY --from=runwisp_build_frontend /output/build/ ./runwisp/apps/runwisp/internal/ui/dist/runwisp/
WORKDIR /workdir/runwisp/apps/runwisp
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir --parents '/output' && \
    RELEASE=1 bash -o pipefail -c 'source "./scripts/metadata.sh" && CGO_ENABLED="0" GOOS="linux" go build -installsuffix cgo -ldflags "$(runner_ldflags) -buildid= -s -w" -buildvcs=false -trimpath -o "/output/runwisp" "./cmd/runwisp"' && \
    strip --strip-all --remove-section='.comment' '/output/runwisp' && \
    chmod 0111 '/output/runwisp'
WORKDIR /workdir
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/runwisp'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=config --chown=homelab:homelab --chmod=0444 /output/config/runwisp.toml /homelab/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/
COPY --chown=homelab:homelab --chmod=0500 ./docker-images/runwisp/app/run-renovate.sh /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=runwisp_build_backend --chown=0:0 --chmod=0111 /output/runwisp /output/usr/bin/
COPY --from=docker_cli --chown=0:0 --chmod=0111 /output/docker /output/usr/bin/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/bin/
COPY --from=busybox --chown=0:0 /output/bin/ /output/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV DOCKER_CERT_PATH="/homelab/tls-certs/client/docker-sockguard" \
    DOCKER_HOST="tcp://docker-sockguard:2375" \
    DOCKER_TLS_VERIFY="1" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="runwisp" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin" \
    RUNWISP_CONFIG="/homelab/tmpfs/runwisp.toml" \
    RUNWISP_DATA="/data" \
    RUNWISP_HOST="0.0.0.0" \
    RUNWISP_LOG_FORMAT="text" \
    RUNWISP_PASSWORD="" \
    RUNWISP_PORT="8080" \
    RUNWISP_SOCKET="/homelab/tmpfs/runwisp.sock" \
    RUNWISP_TRUSTED_PROXIES="172.16.0.0/12" \
    RUNWISP_VIEWER_PASSWORD="" \
    TZ="UTC"
ARG HOMELAB_APP_FULLNAME="placeholder" \
    HOMELAB_APP_SHORTNAME="placeholder" \
    LABEL_REVISION="unknown"
LABEL dev.dozzle.icon="none" \
    org.opencontainers.image.authors="Matej Kosiarcik" \
    org.opencontainers.image.description="${HOMELAB_APP_FULLNAME}" \
    org.opencontainers.image.documentation="https://github.com/matejkosiarcik/homelab/blob/main/docker-compose/${HOMELAB_APP_SHORTNAME}/README.md" \
    org.opencontainers.image.licenses="MIT" \
    org.opencontainers.image.revision="${LABEL_REVISION}" \
    org.opencontainers.image.source="https://github.com/matejkosiarcik/homelab" \
    org.opencontainers.image.title="${HOMELAB_APP_SHORTNAME}" \
    org.opencontainers.image.vendor="Matej Kosiarcik" \
    org.opencontainers.image.version="1.0.0"
USER homelab:homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'cmd://runwisp status'}", "--endpoint", "{url: 'http://localhost:${RUNWISP_PORT:-8080}/runwisp/health'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
