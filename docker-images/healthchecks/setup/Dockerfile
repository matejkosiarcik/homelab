# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM rust:1.95-slim@sha256:e14e87345b4d5964ddcc3491d27ee046a0f23820f340c3c1e24da6880141f7c0 AS entrypoint_rust_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        build-essential cmake file musl-tools perl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    rustup target add "$(uname -m)-unknown-linux-musl"
COPY --from=shared_utils ./entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/healthchecks/setup/entrypoint/Cargo.toml ./docker-images/healthchecks/setup/entrypoint/Cargo.lock /workdir/healthchecks/setup/entrypoint/
WORKDIR /workdir/healthchecks/setup/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY --from=shared_utils ./entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/healthchecks/setup/entrypoint/main.rs ./docker-images/healthchecks/setup/entrypoint/utils.rs /workdir/healthchecks/setup/entrypoint/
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
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS entrypoint_go_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN apk add --no-cache grep binutils file
COPY --from=shared_utils ./entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/healthchecks/setup/entrypoint/main.go ./docker-images/healthchecks/setup/entrypoint/go.mod ./docker-images/healthchecks/setup/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### App config ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS homelab_repository_current_config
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
COPY ./docker-images/healthchecks/setup/extra-entries.yml ./docker-images/healthchecks/setup/parse-app-entry.sh /workdir/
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
COPY ./docker-images/healthchecks/setup/config.yml.j2 /workdir/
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
COPY --from=component_npmconfig /output/.npmrc /root/
COPY ./docker-images/healthchecks/setup/package-lock.json ./docker-images/healthchecks/setup/package.json /workdir/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_nodejs_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline
COPY ./docker-images/healthchecks/setup/tsconfig.json /workdir/
COPY ./docker-images/healthchecks/setup/src/ /workdir/src/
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
COPY --from=config_3 --chown=homelab:homelab --chmod=0444 /output/healthchecks.json /homelab/
COPY --from=app_build --chown=homelab:homelab --chmod=0444 /output/package.json /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/dist/
COPY --from=app_build --chown=homelab:homelab /output/dist/ /homelab/dist/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/node_modules/
COPY --from=app_build --chown=homelab:homelab /output/node_modules/ /homelab/node_modules/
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

FROM gcr.io/distroless/nodejs26-debian13:latest@sha256:351a33934f885827006929ac6195ad0b6dacd860f039285affa9ff7f23daa578 AS final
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
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'file:///homelab/tmpfs/status.txt', body: \"started\\n\"}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
