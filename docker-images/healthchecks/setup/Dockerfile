# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY --from=shared_utils ./entrypoint-rust-project/Cargo.toml ./entrypoint-rust-project/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/sccache,sharing=locked,id=homelab_healthchecks_setup_entrypoint_rust_build_sccache \
    --mount=type=cache,target=/target,sharing=locked,id=homelab_healthchecks_setup_entrypoint_rust_build_cargotargetcache \
    sh '/workdir/compile.sh'

### App config ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS homelab_repository_current_config
USER root
WORKDIR /workdir
COPY --from=shared_utils ./build-utils/prepare-monitoring-inputs.py /workdir/
RUN --mount=type=bind,from=repository_root,source=./sites/home/servers/,target=/workdir/input/sites/home/servers,readonly \
    --mount=type=bind,from=repository_root,source=./docker-compose/,target=/workdir/input/docker-compose,readonly \
    python3 '/workdir/prepare-monitoring-inputs.py' --input '/workdir/input' --output '/output'

FROM --platform=$BUILDPLATFORM component_yq AS config_1
USER root
WORKDIR /workdir
COPY --from=shared_utils ./build-utils/parse-app-entry-utils.sh /workdir/
COPY ./extra-entries.yml ./parse-app-entry.sh /workdir/
COPY --from=homelab_repository_current_config /output/sites/home/servers/ /workdir/sites/home/servers/
COPY --from=homelab_repository_current_config /output/docker-compose/ /workdir/docker-compose/
RUN printf 'apps:\n' >'/workdir/app-entries.yml' && \
    find '/workdir/sites/home/servers' -path '/workdir/sites/home/servers/*/docker-apps/*' -mindepth 3 -maxdepth 3 -type d -not -name '.*' -print0 | xargs -0 -I% sh '/workdir/parse-app-entry.sh' % '/workdir/app-entries.yml' && \
    yq --in-place --yaml-output '.apps |= sort_by(.app, .short_name, .full_name, .domain)' '/workdir/app-entries.yml' && \
    cat './app-entries.yml' './extra-entries.yml' >'./all-entries.yml' && \
    yq '.' './all-entries.yml' >'./apps.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/apps.json' '/output/apps.json'

FROM --platform=$BUILDPLATFORM component_jinja AS config_2
USER root
WORKDIR /workdir
COPY --from=config_1 /output/apps.json /workdir/
COPY ./config.yml.j2 /workdir/
RUN jinja2 --strict --filter custom_filters './config.yml.j2' './apps.json' --format json -o './healthchecks.yml' && \
    if grep --quiet --fixed-strings 'ERROR:' './healthchecks.yml' >'/dev/null' 2>&1; then \
        printf 'Healthchecks config is not valid:\n' >&2 && \
        cat './healthchecks.yml' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/healthchecks.yml' '/output/healthchecks.yml'

FROM --platform=$BUILDPLATFORM component_yq AS config_3
USER root
WORKDIR /workdir
COPY --from=config_2 /output/healthchecks.yml /workdir/
RUN yq '.' './healthchecks.yml' >'./healthchecks.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/healthchecks.json' '/output/healthchecks.json'

### App ###

FROM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS app_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_healthchecks_setup_app_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_healthchecks_setup_app_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils-multiarch file >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_npmconfig /output/.npmrc /root/
COPY ./package-lock.json ./package.json /workdir/
COPY --from=shared_utils ./build-utils/prepare-rolldown.sh /workdir/build-utils/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_healthchecks_setup_app_build_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline && \
    sh '/workdir/build-utils/prepare-rolldown.sh'
COPY ./tsconfig.json /workdir/
COPY ./src/*.ts /workdir/src/
COPY ./vite.config.mts ./rollup.config.mjs ./terser.json /workdir/
COPY --from=shared_utils ./build-utils/package-node-executable.sh ./build-utils/validate-executable.sh /workdir/build-utils/
ARG TARGETARCH
RUN --mount=type=cache,target=/root/.pkg-cache,sharing=shared,id=homelab_healthchecks_setup_app_build_pkgcache \
    if [ "$(uname -m)" = 'x86_64' ] && ! grep -qw 'avx2' /proc/cpuinfo; then \
        export NAPI_RS_FORCE_WASI=error; \
    fi && \
    npm run build && \
    sh '/workdir/build-utils/package-node-executable.sh' '/workdir/dist/main.js' '/output/setup'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=config_3 --chown=homelab:homelab --chmod=0444 /output/healthchecks.json /homelab/
COPY --from=app_build --chown=homelab:homelab --chmod=0500 /output/setup /homelab/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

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
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS final
USER root
RUN --mount=type=bind,from=component_busybox,source=/output/bin/busybox,target=/tmp/busybox,readonly \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HEALTHCHECKS_API_KEY="" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="script-setup" \
    HOMELAB_CONTAINER_VARIANT="default" \
    NODE_OPTIONS="--dns-result-order=ipv4first" \
    PATH="/usr/bin:/bin:${PATH}" \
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
HEALTHCHECK --interval=10s --start-period=4m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'file:///homelab/tmpfs/status.txt', body: \"started\\n\"}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
