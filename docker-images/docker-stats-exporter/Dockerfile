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
RUN mkdir -p '/fsroot/bin' && \
    cp -a '/bin/busybox' '/bin/date' '/bin/sh' '/bin/mktemp' '/bin/rm' '/bin/sleep' '/bin/timeout' '/fsroot/bin/' && \
    find '/fsroot/bin' -type f -exec chmod 0111 {} \;

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir -p '/output/empty.d'

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir -p '/output' && \
    touch '/output/empty.txt'

### Build config ###

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS gitconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_gitconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_gitconfig_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm -rf /var/lib/apt/lists/* && \
    printf '' >'/root/.gitconfig'
# TODO: Re-enable cache below:
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN printf '' >/root/.gitconfig && \
#     { curl --fail --silent 'https://gitcache-github.matejhome.com' || exit 0; } && \
#     git config --global 'url.https://gitcache-github.matejhome.com/.insteadOf' 'https://github.com/'
RUN mkdir -p '/output' && \
    cp -a '/root/.gitconfig' '/output/.gitconfig'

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

FROM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS package_curl_version
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_docker_stats_exporter_package_curl_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_docker_stats_exporter_package_curl_gitman_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/.shared/dependencies/static-curl/gitman.yml /workdir/
COPY --from=gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch
WORKDIR /workdir/gitman-repositories/static-curl
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow origin; \
    fi && \
    tag="$(git tag --merged HEAD --list | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n 1)" && \
    version="${tag}" && \
    test -n "${version}" && \
    mkdir -p '/output' && \
    printf '%s\n' "${version}" >'/output/curl-tag.txt'

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS package_curl_final
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_docker_stats_exporter_package_curl_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_docker_stats_exporter_package_curl_final_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl xz-utils >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=package_curl_version /output/curl-tag.txt /workdir/
RUN tag="$(cat '/workdir/curl-tag.txt')" && \
    asset="curl-linux-$(uname -m)-glibc-${tag}.tar.xz" && \
    tmpdir="$(mktemp -d)" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${tmpdir}/release.html" \
        "https://github.com/stunnel/static-curl/releases/expanded_assets/${tag}" && \
    expected_sha256="$(grep --fixed-strings "aria-label=\"Copy to clipboard digest for ${asset}\"" "${tmpdir}/release.html" | sed -nE 's~.*value="sha256:([0-9a-f]{64})".*~\1~p')" && \
    test "${#expected_sha256}" -eq 64 && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${tmpdir}/curl.tar.xz" \
        "https://github.com/stunnel/static-curl/releases/download/${tag}/${asset}" && \
    printf '%s  %s\n' "${expected_sha256}" "${tmpdir}/curl.tar.xz" >"${tmpdir}/curl.tar.xz.sha256" && \
    sha256sum --check --status "${tmpdir}/curl.tar.xz.sha256" && \
    mkdir -p "${tmpdir}/curl.d" && \
    tar -xJf "${tmpdir}/curl.tar.xz" -C "${tmpdir}/curl.d" && \
    mkdir -p '/output' && \
    mv "${tmpdir}/curl.d/curl" '/output/curl' && \
    chmod 0111 '/output/curl' && \
    rm -rf "${tmpdir}"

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

FROM wywywywy/docker_stats_exporter:20220516@sha256:1e56d63987bbb10fc78ccca97a388e14696e305f52738a1f063e54f04cea779b AS docker_stats_exporter_app
USER root
WORKDIR /workdir
RUN mkdir -p '/output/app' && \
    cp -a '/usr/src/app/.' '/output/app/'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/app/
COPY --from=docker_stats_exporter_app --chown=homelab:homelab /output/app/ /homelab/app/
COPY --chown=homelab:homelab --chmod=0500 ./docker-images/docker-stats-exporter/entrypoint/entrypoint.sh /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./docker-images/docker-stats-exporter/stunnel.conf /homelab/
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
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=busybox --chown=0:0 /fsroot/bin/ /output/usr/bin/
COPY --from=package_curl_final --chown=0:0 --chmod=0111 /output/curl /output/usr/bin/
COPY --from=stunnel_build --chown=0:0 --chmod=0111 /output/stunnel /output/usr/bin/stunnel
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM gcr.io/distroless/nodejs26-debian13:latest@sha256:8a1239acd648b2617d9efeef678e01ab92374afb0996f80458d2ed9175d2dedf AS final
USER root
RUN --mount=type=bind,from=busybox,source=/bin/busybox,target=/tmp/busybox,readonly \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
COPY --from=prefinal /output/ /
WORKDIR /homelab/app
ENV DOCKER_HOST="" \
    DOCKERSTATS_HOSTIP="127.0.0.1" \
    DOCKERSTATS_HOSTPORT="2376" \
    DOCKERSTATS_INTERVAL="60" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="docker-stats-exporter" \
    HOMELAB_CONTAINER_VARIANT="default" \
    NODE_OPTIONS="--dns-result-order=ipv4first" \
    PATH="/nodejs/bin:/usr/bin:/bin:${PATH}" \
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
USER homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:9487'}", "--endpoint", "{url: 'tcpl://:2376'}" ]
ENTRYPOINT [ "/usr/bin/sh", "/homelab/entrypoint.sh" ]
CMD []
