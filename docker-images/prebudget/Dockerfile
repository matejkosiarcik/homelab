# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY --from=shared_utils ./entrypoint-rust-project/Cargo.toml ./entrypoint-rust-project/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/sccache,sharing=locked,id=homelab_prebudget_entrypoint_rust_build_sccache \
    --mount=type=cache,target=/target,sharing=locked,id=homelab_prebudget_entrypoint_rust_build_cargotargetcache \
    sh '/workdir/compile.sh'

### App ###

FROM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS nodejs_backend_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_prebudget_nodejs_backend_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_prebudget_nodejs_backend_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils-multiarch file >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./backend/package-lock.json ./backend/package.json /workdir/
COPY --from=component_npmconfig /output/.npmrc /root/
COPY --from=shared_utils ./build-utils/prepare-rolldown.sh /workdir/build-utils/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_prebudget_nodejs_backend_build_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline && \
    sh '/workdir/build-utils/prepare-rolldown.sh'
COPY ./backend/tsconfig.json /workdir/
COPY ./backend/src/*.ts /workdir/src/
COPY ./backend/vite.config.mts ./backend/rollup.config.mjs ./backend/terser.json /workdir/
COPY --from=shared_utils ./build-utils/package-node-executable.sh ./build-utils/validate-executable.sh /workdir/build-utils/
ARG TARGETARCH
RUN --mount=type=cache,target=/root/.pkg-cache,sharing=shared,id=homelab_prebudget_nodejs_backend_build_pkgcache \
    if [ "$(uname -m)" = 'x86_64' ] && ! grep -qw 'avx2' /proc/cpuinfo; then \
        export NAPI_RS_FORCE_WASI=error; \
    fi && \
    npm run build && \
    sh '/workdir/build-utils/package-node-executable.sh' '/workdir/dist/main.js' '/output/prebudget'

FROM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS nodejs_frontend_build
USER root
WORKDIR /workdir
COPY ./frontend/package-lock.json ./frontend/package.json /workdir/
COPY --from=component_npmconfig /output/.npmrc /root/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_prebudget_nodejs_frontend_build_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline
COPY ./frontend/index.html ./frontend/tsconfig.json ./frontend/vite.config.ts ./frontend/terser.json /workdir/
COPY --parents ./frontend/src/./**/*.ts ./frontend/src/./**/*.vue ./frontend/src/./**/*.css /workdir/src/
RUN npm run build && \
    npx modclean --patterns default:safe --run --error-halt && \
    npx node-prune && \
    npm prune --production && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/package.json' '/workdir/node_modules' '/workdir/dist' '/output/'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/
COPY --from=nodejs_backend_build --chown=homelab:homelab --chmod=0500 /output/prebudget /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/www/
COPY --from=nodejs_frontend_build --chown=homelab:homelab /output/dist/ /homelab/www/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/icons/
COPY --chown=homelab:homelab ./icons/favicon.png ./icons/favicon.ico /homelab/icons/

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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/ssl/certs/
COPY --from=component_ca_certificates --chown=0:0 --chmod=0444 /output/etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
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
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="prebudget" \
    HOMELAB_CONTAINER_VARIANT="default" \
    HOMELAB_CRON_SKIP_INITIAL="1" \
    PASSWORD_ENCRYPTED="" \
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
HEALTHCHECK --interval=10s --start-period=5m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8080/.health'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
