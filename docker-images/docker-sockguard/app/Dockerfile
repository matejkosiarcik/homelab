# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY ./entrypoint/Cargo.toml ./entrypoint/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs /workdir/build/service/entrypoint/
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

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS config
USER root
WORKDIR /workdir
COPY --from=component_envsubst --chmod=0111 /output/envsubst /usr/bin/
ARG HOMELAB_APP_TYPE="placeholder" \
    HOMELAB_APP_SHORTNAME="placeholder"
COPY ./config/${HOMELAB_APP_TYPE}.yaml /workdir/sockguard.yaml
RUN mkdir --parents '/output' && \
    envsubst -no-digit -no-unset -no-empty -i '/workdir/sockguard.yaml' -o '/output/sockguard.yaml'

### App ###

FROM codeswhat/sockguard:3.5.16@sha256:720e23ed105e3db27ef5cf2e14634b9d2c776c1b8de76ec9c419b2027273cd58 AS sockguard_app
USER root
WORKDIR /workdir
RUN --mount=type=bind,from=component_busybox,source=/output/bin/busybox,target=/workdir/busybox,readonly \
    ["/workdir/busybox", "sh", "-c", "/workdir/busybox mkdir -p '/output' && /workdir/busybox cp -a '/sockguard' '/output/sockguard'"]

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=config --chown=homelab:homelab --chmod=0444 /output/sockguard.yaml /homelab/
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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/bin/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=sockguard_app --chown=0:0 --chmod=0111 /output/sockguard /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
ENV AUTH="0" \
    BUILD="0" \
    COMMIT="0" \
    CONFIGS="0" \
    CONTAINERS="0" \
    DISTRIBUTION="0" \
    EVENTS="0" \
    EXEC="0" \
    GRPC="0" \
    IMAGES="0" \
    INFO="0" \
    NETWORKS="0" \
    NODES="0" \
    PING="0" \
    PLUGINS="0" \
    POST="0" \
    SECRETS="0" \
    SERVICES="0" \
    SESSION="0" \
    SWARM="0" \
    SYSTEM="0" \
    TASKS="0" \
    VERSION="0" \
    VOLUMES="0" \
    ALLOW_START="0" \
    ALLOW_STOP="0" \
    ALLOW_RESTART="0" \
    ALLOW_RESTARTS="0" \
    ALLOW_PAUSE="0" \
    ALLOW_UNPAUSE="0" \
    ALLOW_CREATE="0" \
    ALLOW_EXEC="0" \
    ALLOW_KILL="0" \
    ALLOW_DELETE="0" \
    ALLOW_PRUNE="0" \
    SOCKGUARD_ADMIN_ENABLED="false" \
    SOCKGUARD_ADMIN_LISTEN_INSECURE_ALLOW_PLAIN_TCP="false" \
    SOCKGUARD_ADMIN_LISTEN_INSECURE_ALLOW_UNAUTHENTICATED_CLIENTS="false" \
    SOCKGUARD_ADMIN_LISTEN_INSECURE_ALLOW_WIDE_OPEN="false" \
    DOCKER_CERT_PATH="/homelab/tls-certs/client/docker-socket-proxy" \
    DOCKER_HOST="tcp://docker-socket-proxy:2375" \
    DOCKER_TLS_VERIFY="1" \
    SOCKGUARD_HEALTH_ENABLED="true" \
    SOCKGUARD_HEALTH_PATH="/health" \
    SOCKGUARD_METRICS_ENABLED="true" \
    SOCKGUARD_INSECURE_ALLOW_READ_EXFILTRATION="false" \
    SOCKGUARD_UPSTREAM_FLAVOR="docker" \
    SOCKGUARD_UPSTREAM_HIJACK_INACTIVITY_TIMEOUT="15m" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="docker-sockguard" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin:${PATH}" \
    SOCKET_PATH="" \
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8080/health'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
