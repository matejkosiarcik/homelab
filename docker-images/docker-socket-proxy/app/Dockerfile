# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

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

### Empty directory and empty file ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir --parents '/output' && \
    touch '/output/empty.txt'

### Dependencies ###

FROM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS stunnel_version
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_stunnel_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_stunnel_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/docker-socket-proxy/app/stunnel/gitman.yml /workdir/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch
WORKDIR /workdir/gitman-repositories/stunnel
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow origin; \
    fi && \
    tag="$(git tag --merged HEAD --list 'stunnel-*' | grep --extended-regexp '^stunnel-[0-9]+\.[0-9]+$' | sort --version-sort | tail --lines 1)" && \
    version="$(printf '%s\n' "${tag}" | sed --quiet --regexp-extended 's~^stunnel-([0-9]+\.[0-9]+)$~\1~p')" && \
    test -n "${version}" && \
    mkdir --parents '/output' && \
    printf '%s\n' "${version}" >'/output/stunnel-version.txt'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS stunnel_build
USER root
WORKDIR /workdir
RUN apk add --no-cache grep build-base ca-certificates curl file linux-headers openssl-dev openssl-libs-static zlib-static
COPY --from=stunnel_version /output/stunnel-version.txt /workdir/
RUN version="$(cat '/workdir/stunnel-version.txt')" && \
    archive="stunnel-${version}.tar.gz" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${archive}" \
        "https://www.stunnel.org/downloads/${archive}" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${archive}.sha256" \
        "https://www.stunnel.org/downloads/${archive}.sha256" && \
    sha256sum -c "${archive}.sha256" && \
    mkdir -p '/workdir/stunnel' && \
    tar -xzf "${archive}" --strip-components=1 -C '/workdir/stunnel'
WORKDIR /workdir/stunnel
RUN mkdir -p '/output' && \
    CFLAGS='-O2 -fPIE' PATH=".:${PATH}" configure --prefix='/homelab' --with-ssl='/usr' --disable-shared --disable-systemd --disable-libwrap && \
    make -j"$(getconf _NPROCESSORS_ONLN)" && \
    gcc -static-pie -Wl,--build-id=none,-z,noexecstack -o '/output/stunnel' src/stunnel-*.o -lssl -lcrypto -lz && \
    strip --strip-all --remove-section='.comment' '/output/stunnel' && \
    chmod 0111 '/output/stunnel'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/stunnel' --pie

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
COPY ./docker-images/docker-socket-proxy/app/entrypoint/Cargo.toml ./docker-images/docker-socket-proxy/app/entrypoint/Cargo.lock /workdir/docker-socket-proxy/app/entrypoint/
WORKDIR /workdir/docker-socket-proxy/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/docker-socket-proxy/app/entrypoint/main.rs ./docker-images/docker-socket-proxy/app/entrypoint/utils.rs /workdir/docker-socket-proxy/app/entrypoint/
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
COPY ./docker-images/docker-socket-proxy/app/entrypoint/main.go ./docker-images/docker-socket-proxy/app/entrypoint/go.mod ./docker-images/docker-socket-proxy/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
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
RUN sh './validate-executable.sh' '/output/healthcheck'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

### App ###

FROM linuxserver/socket-proxy:3.4.10@sha256:3089d0e7650e5dc15c1188c4a76424c6b940a99d3023cc1454c975d329e7cccd AS app
USER root
WORKDIR /workdir
RUN mkdir -p '/output/bin' '/output/lib' '/output/usr/bin' '/output/usr/lib' '/output/usr/sbin' && \
    cp -a '/bin/busybox' '/bin/cat' '/bin/mkdir' '/bin/sed' '/bin/sh' '/output/bin/' && \
    cp -a '/lib/ld-musl-'*'.so.'* '/lib/libc.musl-'*'.so.'* '/output/lib/' && \
    cp -a '/templates' '/output/' && \
    cp -a '/usr/sbin/haproxy' '/output/usr/bin/' && \
    ln -s '../bin/haproxy' '/output/usr/sbin/haproxy' && \
    cp -a '/usr/lib/libcrypto.so.'* '/usr/lib/libpcre2-8.so.'* '/usr/lib/libssl.so.'* '/usr/lib/libz.so.'* '/output/usr/lib/' && \
    cp -L '/usr/lib/liblua-'*'.so.'* '/output/usr/lib/' && \
    find '/output/bin' -type f -exec chmod 0111 {} \; && \
    chmod 0111 '/output/usr/bin/haproxy' && \
    cp -a '/docker-entrypoint.sh' '/output/docker-entrypoint.sh'

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS app_entrypoint
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_jinja_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_jinja_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./docker-images/docker-socket-proxy/app/docker-entrypoint.sh.patch /workdir/
COPY --from=app --chmod=0555 /output/docker-entrypoint.sh /workdir/
RUN git apply --check '/workdir/docker-entrypoint.sh.patch' && \
    git apply '/workdir/docker-entrypoint.sh.patch' && \
    chmod 0555 '/workdir/docker-entrypoint.sh' && \
    mkdir --parents '/output' && \
    mv '/workdir/docker-entrypoint.sh' '/output/docker-entrypoint.sh'

FROM scratch AS app_final
USER root
WORKDIR /workdir
COPY --from=app /output/ /output/
COPY --from=app_entrypoint --chmod=0555 /output/docker-entrypoint.sh /output/

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./docker-images/docker-socket-proxy/app/stunnel/stunnel.conf /homelab/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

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
COPY --from=app_final --chown=0:0 /output/ /output/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=stunnel_build --chown=0:0 --chmod=0111 /output/stunnel /output/usr/bin/stunnel
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
ENV ALLOW_ARCHIVE="0" \
    ALLOW_CHANGES="0" \
    ALLOW_EXPORT="0" \
    ALLOW_LOGS="0" \
    ALLOW_PAUSE="0" \
    ALLOW_RESTARTS="0" \
    ALLOW_START="0" \
    ALLOW_STOP="0" \
    ALLOW_TOP="0" \
    ALLOW_UNPAUSE="0" \
    AUTH="0" \
    BUILD="0" \
    COMMIT="0" \
    CONFIGS="0" \
    CONTAINERS="0" \
    DISABLE_IPV6="0" \
    DISTRIBUTION="0" \
    EVENTS="0" \
    EXEC="0" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="docker-socket-proxy" \
    HOMELAB_CONTAINER_VARIANT="default" \
    IMAGES="0" \
    INFO="0" \
    LIBPOD_CONTAINERS="0" \
    LIBPOD_EVENTS="0" \
    LIBPOD_EXEC="0" \
    LIBPOD_GENERATE="0" \
    LIBPOD_IMAGES="0" \
    LIBPOD_INFO="0" \
    LIBPOD_MANIFESTS="0" \
    LIBPOD_NETWORKS="0" \
    LIBPOD_PING="0" \
    LIBPOD_PLAY="0" \
    LIBPOD_PODS="0" \
    LIBPOD_SECRETS="0" \
    LIBPOD_SYSTEM="0" \
    LIBPOD_VERSION="0" \
    LIBPOD_VOLUMES="0" \
    LOG_LEVEL="info" \
    NETWORKS="0" \
    NODES="0" \
    PING="1" \
    PLUGINS="0" \
    POST="0" \
    PATH="/usr/bin:/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/sbin:${PATH}" \
    SECRETS="0" \
    SERVICES="0" \
    SESSION="0" \
    SOCKET_PATH="/var/run/docker.sock" \
    STUNNEL_TIMEOUT_CLOSE="900" \
    SWARM="0" \
    SYSTEM="0" \
    TASKS="0" \
    TIMEOUT_CLIENT="15" \
    TIMEOUT_SERVER="15" \
    TZ="UTC" \
    VERSION="0" \
    VOLUMES="0"
VOLUME /var/run/docker.sock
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'tcp://127.0.0.1:2375'}", "--endpoint", "{url: 'tcp://127.0.0.1:2376'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
