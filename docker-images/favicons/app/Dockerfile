# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY --from=shared_utils ./entrypoint-rust-project/Cargo.toml ./entrypoint-rust-project/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/sccache,sharing=locked,id=homelab_favicons_app_entrypoint_rust_build_sccache \
    --mount=type=cache,target=/target,sharing=locked,id=homelab_favicons_app_entrypoint_rust_build_cargotargetcache \
    sh '/workdir/compile.sh'

### App config ###

FROM --platform=$BUILDPLATFORM component_yq AS urls_config_1
USER root
WORKDIR /workdir
ARG HOMELAB_APP_TYPE=".template" \
    HOMELAB_ENV="dev"
COPY --from=repository_root ./docker-compose/${HOMELAB_APP_TYPE}/config.yml /workdir/
# hadolint ignore=SC2016
RUN yq --arg app_type "${HOMELAB_APP_TYPE}" --arg homelab_env "${HOMELAB_ENV}" '\
        def default_object: if . == null or . == "" or . == "undefined" then {} else . end; \
        (.apache.routes | default_object) as $urls | \
        (.favicons | default_object) as $favicons | \
        if (($favicons.default // "") | . != "" and (test("^(@[^/]+|/.*|https?://[^/]+/.*)$") | not)) then \
            error("favicons.default must be @<icon>, /<path> or http(s)://<host>/<path>") \
        else . end | \
        {app_type: $app_type, favicons: $favicons, \
            proxy_urls: (if ($urls | type) == "array" then \
                $urls | map(select(.env == null or .env == $homelab_env) | del(.env) | . as $route | (if (.path | type) == "array" then .path[] else .path end) as $path | $route | .path = $path) \
            else $urls end)} \
    ' '/workdir/config.yml' >'/workdir/app.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/app.json' '/output/app.json'

FROM --platform=$BUILDPLATFORM component_jinja AS urls_config_2
USER root
WORKDIR /workdir
COPY --from=urls_config_1 /output/app.json /workdir/
COPY ./urls.yml.j2 /workdir/
RUN jinja2 --strict --filter custom_filters './urls.yml.j2' './app.json' --format json -o './urls.yml' && \
    if grep --quiet --fixed-strings 'ERROR:' './urls.yml' >'/dev/null' 2>&1; then \
        printf 'URLs config is not valid:\n' >&2 && \
        cat './urls.yml' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/urls.yml' '/output/urls.yml'

FROM --platform=$BUILDPLATFORM component_yq AS urls_config_3
USER root
WORKDIR /workdir
COPY --from=urls_config_2 /output/urls.yml /workdir/
RUN yq '.' '/workdir/urls.yml' >'/workdir/urls.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/urls.json' '/output/urls.json'

### App ###

FROM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS nodejs_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_favicons_app_nodejs_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_favicons_app_nodejs_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils-multiarch file >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./package-lock.json ./package.json /workdir/
COPY --from=component_npmconfig /output/.npmrc /root/
COPY --from=shared_utils ./build-utils/prepare-rolldown.sh /workdir/build-utils/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_favicons_app_nodejs_build_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline && \
    sh '/workdir/build-utils/prepare-rolldown.sh'
COPY ./tsconfig.json /workdir/
COPY ./src/*.ts /workdir/src/
COPY ./test-icons/test.png ./test-icons/test.ico ./test-icons/test.svg /workdir/test-icons/
COPY ./vite.config.mts ./rollup.config.mjs ./terser.json /workdir/
COPY --from=shared_utils ./build-utils/package-node-executable.sh ./build-utils/validate-executable.sh /workdir/build-utils/
ARG TARGETARCH
RUN --mount=type=cache,target=/root/.pkg-cache,sharing=shared,id=homelab_favicons_app_pkgcache \
    if [ "$(uname -m)" = 'x86_64' ] && ! grep -qw 'avx2' /proc/cpuinfo; then \
        export NAPI_RS_FORCE_WASI=error; \
    fi && \
    npm test && \
    npm run build && \
    sh '/workdir/build-utils/package-node-executable.sh' '/workdir/dist/main.js' '/output/favicons' && \
    cp '/workdir/node_modules/@resvg/resvg-wasm/index_bg.wasm' '/output/resvg.wasm'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=nodejs_build --chown=homelab:homelab --chmod=0500 /output/favicons /homelab/
COPY --from=nodejs_build --chown=homelab:homelab --chmod=0400 /output/resvg.wasm /homelab/
COPY --from=urls_config_3 --chown=homelab:homelab --chmod=0444 /output/urls.json /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/icons/
COPY --chown=homelab:homelab ./icons/*.png /homelab/icons/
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

FROM gcr.io/distroless/base-debian13:latest@sha256:923cd61432dc06a56a66d41059814c462411d341c2e5aec92f3f281667a6dd69 AS final
USER root
RUN --mount=type=bind,from=component_busybox,source=/output/bin/busybox,target=/tmp/busybox,readonly \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV FAVICON_PASSWORD="" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="favicons" \
    HOMELAB_CONTAINER_VARIANT="default" \
    NODE_OPTIONS="--dns-result-order=ipv4first" \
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
