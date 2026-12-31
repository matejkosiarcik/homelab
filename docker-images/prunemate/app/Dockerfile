# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM anoniemerd/prunemate:latest@sha256:e18233c23046fc5632617f8d13750897b001b20dc1c78693131ea2955208f0c6 AS prunemate_source

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS prunemate_package
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_prunemate_app_package_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_prunemate_app_package_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        python3 python3-pip >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=prunemate_source /app/requirements.txt /workdir/
RUN python3 -m pip install --no-cache-dir --no-compile --target /output/python-vendor --requirement /workdir/requirements.txt

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS stunnel_version
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_prunemate_app_stunnel_version_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_prunemate_app_stunnel_version_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /runtime/python/ /runtime/python/
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
COPY --from=shared_utils ./stunnel/gitman.yml /workdir/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:/runtime/python/current/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
# Keep the checkout and Git operations in one step so the cache remains available
# hadolint ignore=DL3003
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_prunemate_app_stunnel_version_gitcache \
    retry --times=3 -- gitman install --quiet --fetch && \
    cd /workdir/gitman-repositories/stunnel && \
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
    download() { \
        curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
            --output "$1" "https://www.stunnel.org/downloads/$1" || \
        curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
            --output "$1" "https://www.stunnel.org/archive/${version%%.*}.x/$1"; \
    } && \
    download "${archive}" && \
    download "${archive}.sha256" && \
    sha256sum -c "${archive}.sha256" && \
    mkdir -p '/workdir/stunnel' && \
    tar -xzf "${archive}" --strip-components=1 -C '/workdir/stunnel'
WORKDIR /workdir/stunnel
ARG HOMELAB_BUILD_ENV=dev
RUN case "${HOMELAB_BUILD_ENV}" in \
        dev) optimization='-O0' ;; \
        prod) optimization='-O2' ;; \
        *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;; \
    esac && \
    mkdir -p '/output' && \
    CFLAGS="${optimization} -fPIE" PATH=".:${PATH}" configure --prefix='/homelab' --with-ssl='/usr' --disable-shared --disable-systemd --disable-libwrap && \
    make -j"$(getconf _NPROCESSORS_ONLN)" && \
    gcc -static-pie -Wl,--build-id=none,-z,noexecstack -o '/output/stunnel' src/stunnel-*.o -lssl -lcrypto -lz && \
    strip --strip-all --remove-section='.comment' '/output/stunnel' && \
    chmod 0111 '/output/stunnel'
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/stunnel' --pie

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY --from=shared_utils ./entrypoint-rust-project/Cargo.toml ./entrypoint-rust-project/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/sccache,sharing=locked,id=homelab_prunemate_app_entrypoint_rust_build_sccache \
    --mount=type=cache,target=/target,sharing=locked,id=homelab_prunemate_app_entrypoint_rust_build_cargotargetcache \
    sh '/workdir/compile.sh'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/app/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./config.json ./stunnel.conf /homelab/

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
COPY --from=stunnel_build --chown=0:0 --chmod=0111 /output/stunnel /output/usr/bin/stunnel
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_ca_certificates /output/ /output/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --from=prunemate_package --chown=homelab:homelab /output/python-vendor/ /output/homelab/python-vendor/
COPY --from=prunemate_source --chown=homelab:homelab /app/prunemate.py /output/app/
COPY --from=prunemate_source --chown=homelab:homelab /app/templates/*.html /output/app/templates/
COPY --from=prunemate_source --chown=homelab:homelab /app/static/*.png /app/static/*.svg /output/app/static/
COPY --from=prunemate_source --chown=homelab:homelab /app/static/css/*.css /output/app/static/css/
COPY --from=prunemate_source --chown=homelab:homelab /app/static/js/*.js /output/app/static/js/
COPY --from=prunemate_source --chown=homelab:homelab /app/static/fonts/*.woff2 /output/app/static/fonts/

### Final ###

FROM gcr.io/distroless/python3-debian13:latest@sha256:d8a7b1a5a8bacc87574b8e37fafaa834f87acfca20ee2cbeddda6f4c8fa4764d AS final
USER root
RUN --mount=type=bind,from=component_busybox,source=/output/bin/busybox,target=/tmp/busybox,readonly \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
COPY --from=prefinal /output/ /
WORKDIR /app
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="prunemate" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin:/homelab/python-vendor/bin:${PATH}" \
    PYTHONDONTWRITEBYTECODE="1" \
    PYTHONPATH="/homelab/python-vendor" \
    PYTHONUNBUFFERED="1" \
    PRUNEMATE_API_KEY="" \
    PRUNEMATE_AUTH_PASSWORD_HASH="" \
    PRUNEMATE_AUTH_USER="matej" \
    PRUNEMATE_CONFIG="/homelab/config.json" \
    PRUNEMATE_COOKIE_SECURE="true" \
    PRUNEMATE_DOCKER_HOST="tcp://127.0.0.1:2376" \
    PRUNEMATE_HISTORY="/homelab/data/history.json" \
    PRUNEMATE_LAST_RUN="/homelab/data/last_run_key" \
    PRUNEMATE_LOCK="/homelab/data/prunemate.lock" \
    PRUNEMATE_LOG_FILE="/homelab/logs/app/prunemate.log" \
    PRUNEMATE_SECRET="" \
    PRUNEMATE_STATS="/homelab/data/stats.json" \
    PRUNEMATE_TIME_24H="true" \
    PRUNEMATE_TRUSTED_PROXIES="1" \
    PRUNEMATE_TZ="Europe/Bratislava" \
    TZ="UTC"
ARG HOMELAB_APP_FULLNAME="placeholder" \
    HOMELAB_APP_SHORTNAME="placeholder" \
    LABEL_REVISION="unknown"
LABEL dev.dozzle.icon="none" \
    org.opencontainers.image.authors="Matej Kosiarcik" \
    org.opencontainers.image.description="${HOMELAB_APP_FULLNAME}" \
    org.opencontainers.image.documentation="https://github.com/matejkosiarcik/homelab/blob/main/docker-compose/${HOMELAB_APP_SHORTNAME}/README.md" \
    org.opencontainers.image.licenses="AGPL-3.0" \
    org.opencontainers.image.revision="${LABEL_REVISION}" \
    org.opencontainers.image.source="https://github.com/matejkosiarcik/homelab" \
    org.opencontainers.image.title="${HOMELAB_APP_SHORTNAME}" \
    org.opencontainers.image.vendor="Matej Kosiarcik" \
    org.opencontainers.image.version="1.0.0"
USER homelab:homelab
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8080/healthz'}", "--endpoint", "{url: 'tcpl://:2376'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
