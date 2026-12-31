# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY --from=shared_utils ./entrypoint-rust-project/Cargo.toml ./entrypoint-rust-project/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/sccache,sharing=locked,id=homelab_docker_stats_exporter_app_entrypoint_rust_build_sccache \
    --mount=type=cache,target=/target,sharing=locked,id=homelab_docker_stats_exporter_app_entrypoint_rust_build_cargotargetcache \
    sh '/workdir/compile.sh'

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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/app/
COPY --from=docker_stats_exporter_app --chown=homelab:homelab /output/app/ /homelab/app/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./stunnel.conf /homelab/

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
COPY --from=component_stunnel --chown=0:0 --chmod=0111 /output/stunnel /output/usr/bin/stunnel
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM gcr.io/distroless/nodejs26-debian13:latest@sha256:351a33934f885827006929ac6195ad0b6dacd860f039285affa9ff7f23daa578 AS final
USER root
RUN --mount=type=bind,from=component_busybox,source=/output/bin/busybox,target=/tmp/busybox,readonly \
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
USER homelab:homelab
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:9487'}", "--endpoint", "{url: 'tcpl://:2376'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
