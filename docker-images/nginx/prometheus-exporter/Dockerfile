# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

FROM rust:1.100-slim@sha256:bdf548b9314415469f081d13981d641e7720fb716ca288af2006993cdf8fd819 AS entrypoint_rust_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        build-essential cmake file musl-tools perl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    rustup target add "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/.shared/entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/nginx/prometheus-exporter/entrypoint/Cargo.toml ./docker-images/nginx/prometheus-exporter/entrypoint/Cargo.lock /workdir/nginx/prometheus-exporter/entrypoint/
WORKDIR /workdir/nginx/prometheus-exporter/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/nginx/prometheus-exporter/entrypoint/main.rs ./docker-images/nginx/prometheus-exporter/entrypoint/utils.rs /workdir/nginx/prometheus-exporter/entrypoint/
ENV CARGO_PROFILE_RELEASE_CODEGEN_UNITS="1" \
    CARGO_PROFILE_RELEASE_LTO="fat" \
    CARGO_PROFILE_RELEASE_OPT_LEVEL="3" \
    CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc" \
    CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc"
RUN target="$(uname -m)-unknown-linux-musl" && \
    CC='musl-gcc' RUSTFLAGS='-C target-feature=+crt-static' cargo build --locked --offline --release --target "${target}" && \
    mkdir -p '/output' && \
    cp "./target/${target}/release/entrypoint" '/output/entrypoint' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS entrypoint_go_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN apk add --no-cache grep binutils file
COPY ./docker-images/.shared/entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/nginx/prometheus-exporter/entrypoint/main.go ./docker-images/nginx/prometheus-exporter/entrypoint/go.mod ./docker-images/nginx/prometheus-exporter/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### App ###

FROM nginx/nginx-prometheus-exporter:1.5.5@sha256:11200f6b6b38eafa02976ef5b9685ed55e295c4352aa023e404614d37ffb6f90 AS nginx_prometheus_exporter_app
USER root
WORKDIR /workdir

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS nginx_prometheus_exporter_final
USER root
WORKDIR /workdir
RUN apk add --no-cache grep binutils file
COPY --from=nginx_prometheus_exporter_app --chmod=0700 /usr/bin/nginx-prometheus-exporter /output/nginx-prometheus-exporter
RUN strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/nginx-prometheus-exporter' && \
    chmod 0111 '/output/nginx-prometheus-exporter'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/nginx-prometheus-exporter'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/run/nginx-status-socket/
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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/ssl/certs/
COPY --from=component_ca_certificates --chown=0:0 --chmod=0444 /output/etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=nginx_prometheus_exporter_final --chown=0:0 --chmod=0111 /output/nginx-prometheus-exporter /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
WORKDIR /homelab
COPY --from=prefinal /output/ /
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="nginx-prometheus-exporter" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin:${PATH}" \
    TZ="UTC"
ENTRYPOINT [ "/homelab/entrypoint" ]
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:9113/metrics', bodyRegex: '(?m)^nginx_up 1$'}" ]
CMD [ ]
