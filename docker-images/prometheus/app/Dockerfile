# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY ./entrypoint/Cargo.toml ./entrypoint/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs ./entrypoint/utils.rs /workdir/build/service/entrypoint/
RUN --network=none \
    sh '/workdir/compile.sh'

FROM component_entrypoint_go_builder AS entrypoint_go_build
COPY ./entrypoint/go.mod ./entrypoint/go.sum /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    sh '/workdir/fetch-dependencies.sh'
COPY --parents --from=shared_utils ./entrypoint-go-utils/./**/*.go /workdir/.shared/entrypoint-go-utils/
COPY ./entrypoint/*.go /workdir/build/service/entrypoint/
RUN --network=none \
    --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    sh '/workdir/compile.sh'

### App config ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS homelab_repository_current_config
USER root
WORKDIR /workdir
COPY --from=shared_utils ./build-utils/prepare-monitoring-inputs.py /workdir/
RUN --mount=type=bind,from=repository_root,source=./sites/home/servers/,target=/workdir/input/sites/home/servers,readonly \
    --mount=type=bind,from=repository_root,source=./docker-compose/,target=/workdir/input/docker-compose,readonly \
    python3 '/workdir/prepare-monitoring-inputs.py' --input '/workdir/input' --output '/output'

FROM --platform=$BUILDPLATFORM component_yq AS monitoring_entries
USER root
WORKDIR /workdir
COPY --from=shared_utils ./build-utils/parse-app-entry-utils.sh /workdir/
COPY ./parse-app-entry.sh /workdir/
COPY --from=homelab_repository_current_config /output/sites/home/servers/ /workdir/sites/home/servers/
COPY --from=homelab_repository_current_config /output/docker-compose/ /workdir/docker-compose/
RUN printf 'apps:\n' >'/workdir/app-entries.yml' && \
    find '/workdir/sites/home/servers' -path '/workdir/sites/home/servers/*/docker-apps/*' -mindepth 3 -maxdepth 3 -type d -not -name '.*' -print0 | xargs -0 -I% sh '/workdir/parse-app-entry.sh' % '/workdir/app-entries.yml' && \
    yq --in-place --yaml-output '.apps |= sort_by(.app, .short_name, .full_name, .domain)' '/workdir/app-entries.yml' && \
    yq '.' '/workdir/app-entries.yml' >'/workdir/apps.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/apps.json' '/output/apps.json'

FROM --platform=$BUILDPLATFORM component_jinja AS prometheus_config
USER root
WORKDIR /workdir
COPY --from=monitoring_entries /output/apps.json /workdir/
COPY ./prometheus.yml.j2 /workdir/
RUN jinja2 --strict --filter custom_filters './prometheus.yml.j2' './apps.json' --format json -o './prometheus.yml' && \
    if grep --quiet --fixed-strings 'ERROR:' './prometheus.yml' >'/dev/null' 2>&1; then \
        printf 'Prometheus config is not valid:\n' >&2 && \
        cat './prometheus.yml' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/prometheus.yml' '/output/prometheus.yml'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=prometheus_config --chown=homelab:homelab --chmod=0444 /output/prometheus.yml /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./web.yml /homelab/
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

FROM prom/prometheus:v3.17.0@sha256:a6f2ddb4d32d78318cb4b13444db5bc15121785be19b74599ae1067a9a20761c AS final
USER root
RUN rm -rf '/usr/share/zoneinfo'
ARG GID=1000 \
    UID=1000
COPY --from=prefinal /output/ /
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="prometheus" \
    HOMELAB_CONTAINER_VARIANT="default" \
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:9090/-/ready', basicAuthUsername: 'admin', basicAuthPassword: '${PROMETHEUS__ADMIN_PASSWORD}'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
