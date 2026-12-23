# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# checkov:skip=CKV_DOCKER_8: Must run as root

## Miscellaneous ##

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
COPY --from=shared_utils ./entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./entrypoint/Cargo.toml ./entrypoint/Cargo.lock /workdir/build/service/entrypoint/
WORKDIR /workdir/build/service/entrypoint
RUN sed -i 's~path = "[^"]*entrypoint-rust-utils"~path = "/workdir/.shared/entrypoint-rust-utils"~' './Cargo.toml' && \
    grep --quiet --fixed-strings 'path = "/workdir/.shared/entrypoint-rust-utils"' './Cargo.toml' && \
    mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY --from=shared_utils ./entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./entrypoint/*.rs /workdir/build/service/entrypoint/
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
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS entrypoint_go_build
USER root
WORKDIR /workdir/build/service/entrypoint
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY --from=shared_utils ./entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./entrypoint/*.go ./entrypoint/go.mod ./entrypoint/go.sum /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go mod edit -replace=homelab/entrypointutils=/workdir/.shared/entrypoint-go-utils && \
    retry --times=3 -- go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS samba_exporter_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_samba_prometheus_exporter_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_samba_prometheus_exporter_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /runtime/python/ /runtime/python/
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:/runtime/python/current/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY --from=repository_root ./docker-images/samba/prometheus-exporter/gitman.yml /workdir/
COPY --from=component_gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet && \
    mkdir --parents '/output/gitcache' && \
    cp --recursive '/root/.gitcache/samba_exporter.reference' '/output/gitcache/samba_exporter.reference' && \
    mv '/workdir/gitman-repositories' '/output/gitman-repositories'

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS samba_exporter_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_samba_prometheus_exporter_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_samba_prometheus_exporter_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file git >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=samba_exporter_gitman /output/gitman-repositories/samba_exporter/ ./samba_exporter/
COPY --from=samba_exporter_gitman /output/gitcache/samba_exporter.reference/ /root/.gitcache/samba_exporter.reference/
WORKDIR /workdir/samba_exporter
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go -C './build/workflow' mod download && \
    go -C './src/tobi.backfrak.de/cmd/samba_exporter' mod download && \
    go -C './src/tobi.backfrak.de/cmd/samba_statusd' mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    CGO_ENABLED='0' GOOS='linux' GOFLAGS='-buildvcs=false -installsuffix=cgo -ldflags=-buildid= -trimpath' PATH=".:${PATH}" build.sh build && \
    mkdir --parents '/output' && \
    cp --archive './bin/samba_exporter' './bin/samba_statusd' '/output/' && \
    strip --strip-all --remove-section='.comment' --remove-section=.note.go.buildid --remove-section=.note.gnu.build-id '/output/samba_exporter' && \
    strip --strip-all --remove-section='.comment' --remove-section=.note.go.buildid --remove-section=.note.gnu.build-id '/output/samba_statusd' && \
    chmod 0111 '/output/samba_exporter' '/output/samba_statusd'
WORKDIR /workdir
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/samba_exporter' && \
    sh './validate-executable.sh' '/output/samba_statusd'

### App config ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS app_config
USER root
WORKDIR /workdir
ARG HOMELAB_SAMBA_CONFIG=default
COPY ./config/${HOMELAB_SAMBA_CONFIG}.conf /output/smb.conf

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/
COPY --from=app_config --chown=homelab:homelab --chmod=0444 /output/smb.conf /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/logs/samba/
COPY --from=entrypoint_rust_build --chown=0:0 --chmod=0100 /output/entrypoint /homelab/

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
COPY --from=samba_exporter_build --chown=0:0 --chmod=0111 /output/samba_exporter /output/samba_statusd /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir /homelab/ /output/homelab/

### Final ###

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS final
USER root
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_samba_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_samba_final_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        samba >'/dev/null' && \
    rm --recursive --force \
        '/etc/apparmor.d/samba' \
        '/etc/apt' \
        '/etc/cron.d' \
        '/etc/cron.daily' \
        '/etc/cron.hourly' \
        '/etc/cron.monthly' \
        '/etc/cron.weekly' \
        '/etc/cron.yearly' \
        '/etc/init.d' \
        '/etc/logrotate.d' \
        '/etc/rc0.d' \
        '/etc/rc1.d' \
        '/etc/rc2.d' \
        '/etc/rc3.d' \
        '/etc/rc4.d' \
        '/etc/rc5.d' \
        '/etc/rc6.d' \
        '/etc/rcS.d' \
        '/etc/samba' \
        '/etc/systemd' \
        '/etc/ufw' \
        '/usr/lib/systemd' \
        '/usr/share/applications' \
        '/usr/share/bash-completion' \
        '/usr/share/bug' \
        '/usr/share/doc' \
        '/usr/share/fish' \
        '/usr/share/info' \
        '/usr/share/lintian' \
        '/usr/share/locale' \
        '/usr/share/man' \
        '/usr/share/menu' \
        '/usr/share/misc' \
        '/usr/share/pixmaps' \
        '/usr/share/polkit-1' \
        '/usr/share/samba/admx' \
        '/usr/share/tabset' \
        '/usr/share/terminfo' \
        '/usr/share/zsh' \
        '/var/lib/systemd' \
        /var/lib/apt/lists/* && \
    rm --force \
        '/usr/bin/dbwrap_tool' \
        '/usr/bin/dumpmscat' \
        '/usr/bin/mvxattr' \
        '/usr/bin/net' \
        '/usr/bin/nmblookup' \
        '/usr/bin/oLschema2ldif' \
        '/usr/bin/pdbedit' \
        '/usr/bin/profiles' \
        '/usr/bin/samba-log-parser' \
        '/usr/bin/samba-regedit' \
        '/usr/bin/sharesec' \
        '/usr/bin/smbcontrol' \
        '/usr/bin/winexe' \
        '/usr/libexec/samba/samba-log-parser' \
        '/usr/sbin/eventlogadm' \
        '/usr/sbin/nmbd' \
        '/usr/share/samba/is-configured' \
        '/usr/share/samba/update-apparmor-samba-profile' && \
    rm --recursive --force '/usr/share/zoneinfo'
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HOMELAB_CONTAINER_NAME="samba" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin:${PATH}" \
    SAMBA_GROUP="homelab" \
    SAMBA_PASSWORD="" \
    SAMBA_USERNAME="homelab" \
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
USER root
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "su", "--shell", "/bin/sh", "--command", "exec healthcheck --endpoint '{url: \"tcp://localhost:139\"}' --endpoint '{url: \"tcp://localhost:445\"}' --endpoint '{url: \"http://localhost:9922/metrics\"}' --endpoint '{url: \"process:///samba_statusd\"}'", "homelab" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
