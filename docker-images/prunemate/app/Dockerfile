# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM anoniemerd/prunemate:latest@sha256:e18233c23046fc5632617f8d13750897b001b20dc1c78693131ea2955208f0c6 AS prunemate_source

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS prunemate_patch
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_prunemate_app_patch_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_prunemate_app_patch_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./healthchecks.patch /workdir/
COPY --from=prunemate_source /app/prunemate.py /workdir/
RUN git apply --check '/workdir/healthchecks.patch' && \
    git apply '/workdir/healthchecks.patch'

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
COPY --chown=homelab:homelab --chmod=0444 ./config.json /homelab/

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
COPY --from=component_ca_certificates /output/ /output/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --from=prunemate_package --chown=homelab:homelab /output/python-vendor/ /output/homelab/python-vendor/
COPY --from=prunemate_patch --chown=homelab:homelab /workdir/prunemate.py /output/app/
COPY --chown=homelab:homelab --chmod=0444 ./homelab_healthchecks.py /output/app/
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
    HOMELAB_HEALTHCHECK_URL="" \
    PATH="/usr/bin:/bin:/homelab/python-vendor/bin:${PATH}" \
    PYTHONDONTWRITEBYTECODE="1" \
    PYTHONPATH="/homelab/python-vendor" \
    PYTHONUNBUFFERED="1" \
    PRUNEMATE_API_KEY="" \
    PRUNEMATE_AUTH_PASSWORD_HASH="" \
    PRUNEMATE_AUTH_USER="matej" \
    PRUNEMATE_CERTS_DIR="/homelab/prunemate-certs" \
    PRUNEMATE_CONFIG="/homelab/config.json" \
    PRUNEMATE_COOKIE_SECURE="true" \
    PRUNEMATE_DOCKER_HOST="tcp://docker-mock:2375" \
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
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8080/healthz'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
