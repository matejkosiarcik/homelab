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
COPY ./entrypoint/Cargo.toml ./entrypoint/Cargo.lock /workdir/build/service/entrypoint/
WORKDIR /workdir/build/service/entrypoint
RUN sed -i 's~path = "[^"]*entrypoint-rust-utils"~path = "/workdir/.shared/entrypoint-rust-utils"~' './Cargo.toml' && \
    grep --quiet --fixed-strings 'path = "/workdir/.shared/entrypoint-rust-utils"' './Cargo.toml' && \
    mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY --from=shared_utils ./entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./entrypoint/*.rs /workdir/build/service/entrypoint/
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
WORKDIR /workdir/build/service/entrypoint
RUN apk add --no-cache grep binutils file
COPY --from=shared_utils ./entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./entrypoint/*.go ./entrypoint/go.mod ./entrypoint/go.sum /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=/workdir/.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### App config ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS config_1
USER root
WORKDIR /workdir
ARG HOMELAB_APP_EXTERNAL_DOMAIN=placeholder.example.com \
    HOMELAB_APP_EXTERNAL_IP=127.0.0.1 \
    HOMELAB_APP_EXTERNAL_URL=https://placeholder.example.com \
    HOMELAB_APP_FULLNAME=placeholder \
    HOMELAB_APP_SHORTNAME=placeholder \
    HOMELAB_APP_TYPE=placeholder \
    HOMELAB_ENV=dev
RUN printf 'env:\n' >>'./config-data.yml' && \
    printf '  HOMELAB_APP_EXTERNAL_DOMAIN: %s\n' "${HOMELAB_APP_EXTERNAL_DOMAIN}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_EXTERNAL_IP: %s\n' "${HOMELAB_APP_EXTERNAL_IP}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_EXTERNAL_URL: %s\n' "${HOMELAB_APP_EXTERNAL_URL}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_FULLNAME: %s\n' "${HOMELAB_APP_FULLNAME}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_SHORTNAME: %s\n' "${HOMELAB_APP_SHORTNAME}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_TYPE: %s\n' "${HOMELAB_APP_TYPE}" >>'./config-data.yml' && \
    printf '  HOMELAB_ENV: %s\n' "${HOMELAB_ENV}" >>'./config-data.yml' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/config-data.yml' '/output/config-data.yml'

FROM --platform=$BUILDPLATFORM component_yq AS config_2
USER root
WORKDIR /workdir
COPY --from=config_1 /output/config-data.yml /workdir/
RUN yq . './config-data.yml' >'./config-data.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/config-data.json' '/output/config-data.json'

FROM --platform=$BUILDPLATFORM component_jinja AS config_3
USER root
WORKDIR /workdir
COPY --from=config_2 /output/config-data.json /workdir/
ARG CONFIG=default
COPY ./${CONFIG}.conf.j2 /workdir/unbound.conf.j2
RUN jinja2 --strict --filter custom_filters './unbound.conf.j2' './config-data.json' --format json -o './unbound.conf' && \
    if grep --quiet --fixed-strings 'ERROR:' './unbound.conf' >'/dev/null' 2>&1; then \
        printf 'Unbound config is not valid:\n' >&2 && \
        cat './unbound.conf' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/unbound.conf' '/output/unbound.conf'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS config_4
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_unbound_config_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_unbound_config_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        moreutils >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=config_3 /output/unbound.conf /workdir/
RUN cat -s './unbound.conf' | sponge './unbound.conf' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/unbound.conf' '/output/unbound.conf'

### App ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS unbound_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_unbound_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_unbound_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /runtime/python/ /runtime/python/
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:/runtime/python/current/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./gitman.yml /workdir/
COPY --from=component_gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch && \
    if [ "$(git -C '/workdir/gitman-repositories/unbound' rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git -C '/workdir/gitman-repositories/unbound' fetch --unshallow origin; \
    fi && \
    tag="$(git -C '/workdir/gitman-repositories/unbound' tag --merged HEAD --list 'release-*' | grep --extended-regexp '^release-[0-9]+\.[0-9]+\.[0-9]+$' | sort --version-sort | tail --lines 1)" && \
    version="$(printf '%s\n' "${tag}" | sed --quiet --regexp-extended 's~^release-([0-9]+\.[0-9]+\.[0-9]+)$~\1~p')" && \
    test -n "${version}" && \
    mkdir --parents '/output' && \
    printf '%s\n' "${version}" >'/output/unbound-version.txt'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS unbound_build
USER root
WORKDIR /workdir
RUN apk add --no-cache --no-progress grep build-base ca-certificates curl expat-dev expat-static file binutils libevent-dev libevent-static linux-headers openssl-dev openssl-libs-static
COPY --from=unbound_gitman /output/unbound-version.txt /workdir/
RUN unbound_version="$(cat '/workdir/unbound-version.txt')" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output '/workdir/unbound.tar.gz' "https://nlnetlabs.nl/downloads/unbound/unbound-${unbound_version}.tar.gz" && \
    mkdir -p '/workdir/unbound' && \
    tar -xzf '/workdir/unbound.tar.gz' --strip-components=1 -C '/workdir/unbound' && \
    rm '/workdir/unbound.tar.gz'
WORKDIR /workdir/unbound
RUN mkdir -p '/output' && \
    CFLAGS='-Os -flto=auto' LDFLAGS='-Os -flto=auto -Wl,-O1,--build-id=none' './configure' \
        --prefix='/homelab' \
        --sysconfdir='/homelab' \
        --with-conf-file='/homelab/unbound.conf' \
        --with-pidfile='/run/unbound.pid' \
        --with-username= \
        --with-chroot-dir= \
        --with-libevent \
        --enable-subnet \
        --enable-fully-static \
        --disable-shared && \
    make -j"$(nproc)" unbound unbound-checkconf unbound-control && \
    cp -a './unbound' './unbound-checkconf' './unbound-control' '/output/' && \
    strip --strip-all --remove-section='.comment' '/output/unbound' '/output/unbound-checkconf' '/output/unbound-control' && \
    chmod 0111 '/output/unbound' '/output/unbound-checkconf' '/output/unbound-control'
WORKDIR /workdir
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/unbound' && \
    sh '/workdir/validate-executable.sh' '/output/unbound-checkconf' && \
    sh '/workdir/validate-executable.sh' '/output/unbound-control'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=config_4 --chown=homelab:homelab --chmod=0444 /output/unbound.conf /homelab/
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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/bin/
COPY --from=component_busybox --chown=0:0 --chmod=0111 /output/bin/busybox /output/bin/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=unbound_build --chown=0:0 --chmod=0111 /output/unbound /output/unbound-checkconf /output/unbound-control /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="unbound" \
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "/bin/busybox", "sh", "-c", "unbound-control -q -c '/homelab/unbound.conf' status && exec healthcheck --endpoint '{url: \"tcp://127.0.0.1:53\"}' --endpoint '{url: \"udpl://:53\"}'" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
