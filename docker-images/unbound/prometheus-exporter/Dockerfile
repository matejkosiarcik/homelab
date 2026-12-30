# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY --from=shared_utils ./entrypoint-rust-project/Cargo.toml ./entrypoint-rust-project/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/main.rs /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/sccache,sharing=locked,id=homelab_unbound_prometheus_exporter_entrypoint_rust_build_sccache \
    --mount=type=cache,target=/target,sharing=locked,id=homelab_unbound_prometheus_exporter_entrypoint_rust_build_cargotargetcache \
    sh '/workdir/compile.sh'

### App ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS unbound_prometheus_exporter_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /runtime/python/ /runtime/python/
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
COPY ./gitman.yml /workdir/
COPY --from=component_gitconfig /output/.gitconfig /root/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:/runtime/python/current/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_gitman_gitcache \
    retry --times=3 -- gitman install --quiet && \
    find '.' -type d -name '.git' -prune -exec rm --recursive --force {} \; && \
    mkdir --parents '/output' && \
    mv '/workdir/gitman-repositories' '/output/gitman-repositories'

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS unbound_prometheus_exporter_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=unbound_prometheus_exporter_gitman /output/gitman-repositories/unbound_exporter/ /workdir/unbound_exporter/
WORKDIR /workdir/unbound_exporter
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_build_gomodcache \
    retry --times=3 --delay=10 -- go mod download
ARG HOMELAB_BUILD_ENV=dev
# Go parses the quotes in GOFLAGS to keep the compiler flags together
# hadolint ignore=SC2090
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_build_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_unbound_prometheus_exporter_unbound_prometheus_exporter_build_gobuildcache \
    case "${HOMELAB_BUILD_ENV}" in \
        dev) export GOFLAGS="'-gcflags=all=-N -l'" ;; \
        prod) export GOFLAGS='' ;; \
        *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;; \
    esac && \
    mkdir --parents '/output' && \
    CGO_ENABLED='0' GOOS='linux' retry --times=3 --delay=10 -- go build -installsuffix cgo -o '/output/unbound_exporter' -ldflags='-s -w -buildid=' -buildvcs=false -trimpath && \
    strip --strip-all --remove-section='.comment' '/output/unbound_exporter' && \
    chmod 0111 '/output/unbound_exporter'
WORKDIR /workdir
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/unbound_exporter'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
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
COPY --from=unbound_prometheus_exporter_build --chown=0:0 --chmod=0111 /output/unbound_exporter /output/usr/bin/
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
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="unbound-prometheus-exporter" \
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
HEALTHCHECK --interval=10s --start-period=1m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:9167/metrics'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
