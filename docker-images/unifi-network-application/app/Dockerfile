# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# checkov:skip=CKV_DOCKER_8: Must run as root initially, and the linuxserver.io image switches to nonroot after it starts

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS user_setup
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_unifi_network_application_user_setup_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_unifi_network_application_user_setup_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        moreutils && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    grep --extended-regexp '^homelab:' <'/etc/group' | sed 's~^homelab~abc~' | sponge --append '/etc/group' && \
    grep --extended-regexp '^homelab:' <'/etc/passwd' | sed 's~^homelab~abc~' | sponge --append '/etc/passwd' && \
    grep --extended-regexp '^homelab:' <'/etc/group' | sed 's~^homelab~unifi~' | sponge --append '/etc/group' && \
    grep --extended-regexp '^homelab:' <'/etc/passwd' | sed 's~^homelab~unifi~' | sponge --append '/etc/passwd' && \
    pwconv && \
    passwd --lock homelab && \
    passwd --lock abc && \
    passwd --lock unifi

### Empty directory and empty file ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir --parents '/output' && \
    touch '/output/empty.txt'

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
COPY ./docker-images/.shared/entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/.shared/entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/unifi-network-application/app/entrypoint/Cargo.toml ./docker-images/unifi-network-application/app/entrypoint/Cargo.lock /workdir/unifi-network-application/app/entrypoint/
WORKDIR /workdir/unifi-network-application/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/unifi-network-application/app/entrypoint/main.rs ./docker-images/unifi-network-application/app/entrypoint/utils.rs /workdir/unifi-network-application/app/entrypoint/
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
COPY ./docker-images/unifi-network-application/app/entrypoint/main.go ./docker-images/unifi-network-application/app/entrypoint/go.mod ./docker-images/unifi-network-application/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS healthcheck_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_healthcheck_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_healthcheck_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./docker-images/.shared/healthcheck/main.go ./docker-images/.shared/healthcheck/go.mod ./docker-images/.shared/healthcheck/go.sum /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    retry --times=3 -- go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/healthcheck' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/healthcheck' && \
    chmod 0111 '/output/healthcheck'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh './validate-executable.sh' '/output/healthcheck'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

### App ###

FROM linuxserver/unifi-network-application:10.6.109@sha256:6894641535ce0f052802fa9090789601148f1854fc9a147d88fd7018960f1fc2 AS app
USER root
WORKDIR /workdir
RUN mkdir -p '/output/original/defaults' && \
    cp -R '/defaults/.' '/output/original/defaults'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/original/
COPY --from=app --chown=homelab:homelab /output/original/ /homelab/original/
COPY --from=entrypoint_rust_build --chown=0:0 --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir /homelab/ /output/homelab/

### Final ###

FROM linuxserver/unifi-network-application:10.6.109@sha256:6894641535ce0f052802fa9090789601148f1854fc9a147d88fd7018960f1fc2 AS final
USER root
RUN --mount=type=bind,from=prefinal,source=/etc/passwd,target=/etc/passwd,readonly \
    --mount=type=bind,from=prefinal,source=/etc/group,target=/etc/group,readonly \
    rm --recursive --force '/usr/share/zoneinfo' && \
    find '.' \( -name 'favicon*.png' -or -name 'favicon*.ico' \) -type f -regex ".+/webapps/ROOT/app-unifi/angular/.+/images/favicons/.+" -exec cp {} './webapps/ROOT/app-unifi/angular/' \; && \
    if [ ! -e './webapps/ROOT/app-unifi/angular/favicon.ico' ]; then \
        printf 'File "favicon.ico" not found\n' >&2 && \
        exit 1 && \
    true; fi && \
    ln -s '/config/data' '/usr/lib/unifi/data' && \
    ln -s '/config/logs' '/usr/lib/unifi/logs' && \
    ln -s '/run/unifi' '/usr/lib/unifi/run' && \
    rm --recursive --force '/defaults' && \
    chown -R homelab:homelab '/usr/lib/unifi'
COPY --from=prefinal /output/ /
ARG GID=1000 \
    UID=1000
# checkov:skip=CKV_SECRET_6: false positive in timezone
ENV FILE__MONGO_PASS="/homelab/mongodb-password.txt" \
    HOMELAB_CONTAINER_NAME="unificontroller" \
    HOMELAB_CONTAINER_VARIANT="default" \
    MEM_LIMIT="2048" \
    MEM_STARTUP="2048" \
    MONGO_AUTHSOURCE="admin" \
    MONGO_DBNAME="unifi" \
    MONGO_HOST="mongodb" \
    MONGO_PORT="27017" \
    MONGO_TLS="true" \
    MONGO_USER="unifi" \
    PATH="/usr/bin:/bin:${PATH}" \
    PGID="${GID}" \
    PUID="${UID}" \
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
USER root
HEALTHCHECK --interval=10s --start-period=6m --timeout=5s --retries=2 CMD [ "/bin/sh", "-c", "portal_http_port=\"$(grep 'portal.http.port' </defaults/system.properties | sed --regexp-extended 's~^.+=~~')\" && portal_https_port=\"$(grep 'portal.https.port' </defaults/system.properties | sed --regexp-extended 's~^.+=~~')\" && http_port=\"$(grep 'unifi.http.port' </defaults/system.properties | sed --regexp-extended 's~^.+=~~')\" && https_port=\"$(grep 'unifi.https.port' </defaults/system.properties | sed --regexp-extended 's~^.+=~~')\" && throughput_port=\"$(grep 'unifi.throughput.port' </defaults/system.properties | sed --regexp-extended 's~^.+=~~')\" && stun_port=\"$(grep 'unifi.stun.port' </defaults/system.properties | sed --regexp-extended 's~^.+=~~')\" && export portal_http_port portal_https_port http_port https_port throughput_port stun_port && exec healthcheck --endpoint '{url: \"http://localhost:${http_port}/\", noRedirect: true}' --endpoint '{url: \"https://localhost:${https_port}/status\", insecure: true, bodyJSON: \".meta.up == true\"}' --endpoint '{url: \"https://localhost:${portal_https_port}/\", status: \"200-399,400\", noRedirect: true, insecure: true}' --endpoint '{url: \"http://localhost:${portal_http_port}/\", status: \"200-399,400\", noRedirect: true}' --endpoint '{url: \"tcpl://:${throughput_port}\"}' --endpoint '{url: \"udpl://:${stun_port}\"}' --endpoint '{url: \"udpl://:5514\"}' --endpoint '{url: \"udpl://:10001\"}'" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
