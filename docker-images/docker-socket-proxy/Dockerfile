# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS user_setup
USER root
WORKDIR /workdir
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
ARG GID=1000 \
    UID=1000
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
RUN sh '/workdir/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### BusyBox, empty directory, and empty file ###

FROM busybox:1.38.0-uclibc@sha256:b2e35951f72501f6a99f1bf45bcfe6d4795be08c518c2f97d0ed2fe776958a3b AS busybox
USER root
WORKDIR /workdir

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir -p '/output/empty.d'

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir -p '/output' && \
    touch '/output/empty.txt'

### Dependencies ###

FROM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS stunnel_version
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_stunnel_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_stunnel_gitman_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/docker-socket-proxy/stunnel/gitman.yml /workdir/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch
WORKDIR /workdir/gitman-repositories/stunnel
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow origin; \
    fi && \
    tag="$(git tag --merged HEAD --list 'stunnel-*' | grep -E '^stunnel-[0-9]+\.[0-9]+$' | sort -V | tail -n 1)" && \
    version="$(printf '%s\n' "${tag}" | sed -nE 's~^stunnel-([0-9]+\.[0-9]+)$~\1~p')" && \
    test -n "${version}" && \
    mkdir -p '/output' && \
    printf '%s\n' "${version}" >'/output/stunnel-version.txt'

FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS stunnel_build
USER root
WORKDIR /workdir
RUN apk add --no-cache build-base ca-certificates curl file linux-headers openssl-dev openssl-libs-static zlib-static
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
    PATH=".:${PATH}" configure --prefix='/homelab' --with-ssl='/usr' --disable-shared --disable-systemd --disable-libwrap && \
    make -j"$(getconf _NPROCESSORS_ONLN)" && \
    gcc -static -no-pie -Wl,--build-id=none,-z,noexecstack -o '/output/stunnel' src/stunnel-*.o -lssl -lcrypto -lz && \
    strip --strip-all --remove-section='.comment' '/output/stunnel' && \
    chmod 0111 '/output/stunnel'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/stunnel'

FROM golang:1.27.4-trixie@sha256:0265811751813d84b20ece57dc7af6c2f9832595c5e8dc3d138f05aca9f9bf28 AS envsubst_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_envsubst_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_envsubst_build_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        binutils file >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY ./docker-images/.shared/dependencies/envsubst/go.mod /workdir/
# hadolint ignore=DL3062 # False positive - a specific version is used
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    envsubst_version="$(grep "github.com/a8m/envsubst" <'/workdir/go.mod' | cut -d ' ' -f 3)" && \
    CGO_ENABLED='0' GOOS='linux' go install -installsuffix cgo -ldflags='-s -w -buildid=' -buildvcs=false -trimpath "github.com/a8m/envsubst/cmd/envsubst@${envsubst_version}" && \
    strip --strip-all --remove-section='.comment' '/go/bin/envsubst' && \
    mkdir -p '/output' && \
    mv '/go/bin/envsubst' '/output/envsubst' && \
    chmod 0111 '/output/envsubst'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/envsubst'

FROM golang:1.27.4-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS healthcheck_build
USER root
WORKDIR /workdir
RUN apk add --no-cache binutils file
COPY ./docker-images/.shared/healthcheck/main.go ./docker-images/.shared/healthcheck/go.mod ./docker-images/.shared/healthcheck/go.sum /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/healthcheck' -buildvcs=false -trimpath . && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/healthcheck' && \
    chmod 0111 '/output/healthcheck'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh './validate-executable.sh' '/output/healthcheck'

FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

### App ###

FROM linuxserver/socket-proxy:3.4.9@sha256:0d164a964d46a6981b97fd82809175f7348720f43db7b54856aebbfbfb3c35f2 AS app
USER root
WORKDIR /workdir
RUN mkdir -p '/approot/bin' '/approot/lib' '/approot/usr/bin' '/approot/usr/lib' '/approot/usr/sbin' && \
    cp -a '/bin/busybox' '/bin/cat' '/bin/mkdir' '/bin/mktemp' '/bin/rm' '/bin/sed' '/bin/sh' '/bin/sleep' '/approot/bin/' && \
    cp -a /lib/ld-musl-*.so.* /lib/libc.musl-*.so.* '/approot/lib/' && \
    cp -a '/templates' '/approot/' && \
    cp -a '/usr/sbin/haproxy' '/approot/usr/bin/' && \
    ln -s '../bin/haproxy' '/approot/usr/sbin/haproxy' && \
    cp -a /usr/lib/libcrypto.so.* /usr/lib/libpcre2-8.so.* /usr/lib/libssl.so.* /usr/lib/libz.so.* '/approot/usr/lib/' && \
    cp -L /usr/lib/liblua-*.so.* '/approot/usr/lib/' && \
    find '/approot/bin' -type f -exec chmod 0111 {} \; && \
    chmod 0111 '/approot/usr/bin/haproxy' && \
    mkdir -p '/output' && \
    cp -a '/docker-entrypoint.sh' '/output/docker-entrypoint.sh'

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS app_entrypoint
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_jinja_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_jinja_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        git >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY ./docker-images/docker-socket-proxy/docker-entrypoint.sh.patch /workdir/
COPY --from=app --chmod=0555 /output/docker-entrypoint.sh /workdir/
RUN git apply --check '/workdir/docker-entrypoint.sh.patch' && \
    git apply '/workdir/docker-entrypoint.sh.patch' && \
    chmod 0555 '/workdir/docker-entrypoint.sh' && \
    mkdir -p '/output' && \
    mv '/workdir/docker-entrypoint.sh' '/output/docker-entrypoint.sh'

FROM scratch AS app_final
USER root
WORKDIR /workdir
COPY --from=app /approot/ /output/approot/
COPY --from=app_entrypoint --chmod=0555 /output/docker-entrypoint.sh /output/approot/

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./docker-images/docker-socket-proxy/stunnel/stunnel.conf /homelab/
COPY --chown=homelab:homelab --chmod=0500 ./docker-images/docker-socket-proxy/entrypoint/entrypoint.sh /homelab/
COPY --chown=homelab:homelab --chmod=0400 ./docker-images/.shared/entrypoint-utils/check-volume.sh /homelab/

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
COPY --from=app_final --chown=0:0 /output/approot/ /output/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=stunnel_build --chown=0:0 --chmod=0111 /output/stunnel /output/usr/bin/stunnel
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=envsubst_build --chown=0:0 --chmod=0111 /output/envsubst /output/usr/bin/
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
USER homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'tcp://127.0.0.1:2375'}", "--endpoint", "{url: 'tcp://127.0.0.1:2376'}" ]
ENTRYPOINT [ "/bin/sh", "/homelab/entrypoint.sh" ]
CMD []
