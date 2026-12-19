# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# checkov:skip=CKV_DOCKER_8: Must run as root

## Miscellaneous ##

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:353279db7fe205451ab3aaf24621c31ce51c344b72fc8a1e9e8003dc03833747 AS user_setup
USER root
WORKDIR /workdir
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### Empty directory and empty file ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:353279db7fe205451ab3aaf24621c31ce51c344b72fc8a1e9e8003dc03833747 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:353279db7fe205451ab3aaf24621c31ce51c344b72fc8a1e9e8003dc03833747 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir --parents '/output' && \
    touch '/output/empty.txt'

### Build config ###

FROM debian:13.8-slim@sha256:353279db7fe205451ab3aaf24621c31ce51c344b72fc8a1e9e8003dc03833747 AS gitconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_gitconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_gitconfig_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    printf '' >'/root/.gitconfig'
# TODO: Re-enable cache below:
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN printf '' >/root/.gitconfig && \
#     { curl --fail --silent 'https://gitcache-github.matejhome.com' || exit 0; } && \
#     git config --global 'url.https://gitcache-github.matejhome.com/.insteadOf' 'https://github.com/'
RUN mkdir --parents '/output' && \
    cp --archive '/root/.gitconfig' '/output/.gitconfig'

### Dependencies ###

FROM golang:1.27.5-trixie@sha256:0927a69e8e51ee2a7c8a9eebd81faf0dc9b363f3192a7e84f8c9b41635565f3c AS entrypoint_build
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
COPY ./docker-images/samba/app/entrypoint/main.go ./docker-images/samba/app/entrypoint/go.mod ./docker-images/samba/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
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

FROM python:3.15.3-slim@sha256:b70a7fb3e60ceaf202ec9643be7d05cfddd334840ec58c54cda64242d743e41d AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM python:3.15.3-slim@sha256:b70a7fb3e60ceaf202ec9643be7d05cfddd334840ec58c54cda64242d743e41d AS samba_exporter_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_samba_prometheus_exporter_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_samba_prometheus_exporter_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/samba/prometheus-exporter/gitman.yml /workdir/
COPY --from=gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet && \
    mkdir --parents '/output/gitcache' && \
    cp --recursive '/root/.gitcache/samba_exporter.reference' '/output/gitcache/samba_exporter.reference' && \
    mv '/workdir/gitman-repositories' '/output/gitman-repositories'

FROM golang:1.27.5-trixie@sha256:0927a69e8e51ee2a7c8a9eebd81faf0dc9b363f3192a7e84f8c9b41635565f3c AS samba_exporter_build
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
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/samba_exporter' && \
    sh './validate-executable.sh' '/output/samba_statusd'

FROM golang:1.27.5-trixie@sha256:0927a69e8e51ee2a7c8a9eebd81faf0dc9b363f3192a7e84f8c9b41635565f3c AS healthcheck_build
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
RUN sh './validate-executable.sh' '/output/healthcheck'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

### App config ###

FROM debian:13.8-slim@sha256:353279db7fe205451ab3aaf24621c31ce51c344b72fc8a1e9e8003dc03833747 AS app_config
USER root
WORKDIR /workdir
ARG HOMELAB_SAMBA_CONFIG=default
COPY ./docker-images/samba/app/config/${HOMELAB_SAMBA_CONFIG}.conf /output/smb.conf

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/
COPY --from=app_config --chown=homelab:homelab --chmod=0444 /output/smb.conf /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/logs/samba/
COPY --from=entrypoint_build --chown=0:0 --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=samba_exporter_build --chown=0:0 --chmod=0111 /output/samba_exporter /output/samba_statusd /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir /homelab/ /output/homelab/

### Final ###

FROM debian:13.8-slim@sha256:353279db7fe205451ab3aaf24621c31ce51c344b72fc8a1e9e8003dc03833747 AS final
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
