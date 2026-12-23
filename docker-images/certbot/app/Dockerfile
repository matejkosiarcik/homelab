# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM rust:1.95-slim AS entrypoint_rust_build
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
COPY ./docker-images/.shared/cron-utils/entrypoint/Cargo.toml ./docker-images/.shared/cron-utils/entrypoint/Cargo.lock /workdir/.shared/cron-utils/entrypoint/
WORKDIR /workdir/.shared/cron-utils/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/.shared/cron-utils/entrypoint/main.rs ./docker-images/.shared/cron-utils/entrypoint/utils.rs /workdir/.shared/cron-utils/entrypoint/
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
COPY ./docker-images/.shared/cron-utils/entrypoint/main.go ./docker-images/.shared/cron-utils/entrypoint/go.mod ./docker-images/.shared/cron-utils/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata py3-tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp '/usr/share/zoneinfo/zone1970.tab' '/usr/share/zoneinfo/zone.tab' '/usr/share/zoneinfo/iso3166.tab' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/' && \
    cp /usr/lib/python3.*/site-packages/tzdata/zoneinfo/tzdata.zi '/output/usr/share/zoneinfo/'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/certs/letsencrypt/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/
COPY --chown=homelab:homelab --chmod=0555 ./docker-images/.shared/cron-utils/cron-wrapper.sh /homelab/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./docker-images/certbot/app/crontab.cron /homelab/
COPY --chown=homelab:homelab --chmod=0555 ./docker-images/certbot/app/main.sh ./docker-images/certbot/app/certbot-hook-after.sh ./docker-images/certbot/app/certbot-hook-before.sh /homelab/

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
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/ssl/certs/
COPY --from=component_ca_certificates --chown=0:0 --chmod=0444 /output/etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_supercronic --chown=0:0 --chmod=0111 /output/supercronic /output/usr/bin/
COPY --from=component_curl --chown=0:0 --chmod=0111 /output/curl /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS final
USER root
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_certbot_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_certbot_final_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        certbot jq xz-utils >'/dev/null' && \
    rm --recursive --force \
        '/etc/apt' \
        '/etc/cron.d' \
        '/etc/cron.daily' \
        '/etc/cron.hourly' \
        '/etc/cron.monthly' \
        '/etc/cron.weekly' \
        '/etc/cron.yearly' \
        '/etc/init.d' \
        '/etc/logrotate.d' \
        '/etc/rc0.d' \
        '/etc/rc1.d' \
        '/etc/rc2.d' \
        '/etc/rc3.d' \
        '/etc/rc4.d' \
        '/etc/rc5.d' \
        '/etc/rc6.d' \
        '/etc/rcS.d' \
        '/etc/systemd' \
        '/etc/ufw' \
        '/usr/lib/python3/dist-packages/acme/_internal/tests' \
        '/usr/lib/python3/dist-packages/certbot/_internal/tests' \
        '/usr/lib/python3/dist-packages/certbot/tests' \
        '/usr/lib/systemd' \
        '/usr/share/applications' \
        '/usr/share/bash-completion' \
        '/usr/share/bug' \
        '/usr/share/doc' \
        '/usr/share/fish' \
        '/usr/share/info' \
        '/usr/share/lintian' \
        '/usr/share/locale' \
        '/usr/share/man' \
        '/usr/share/menu' \
        '/usr/share/misc' \
        '/usr/share/pixmaps' \
        '/usr/share/polkit-1' \
        '/usr/share/tabset' \
        '/usr/share/terminfo' \
        '/usr/share/zsh' \
        /var/lib/apt/lists/* && \
    rm --force \
        '/usr/bin/c_rehash' \
        '/usr/bin/letsencrypt' \
        '/usr/bin/lzcat' \
        '/usr/bin/lzcmp' \
        '/usr/bin/lzdiff' \
        '/usr/bin/lzegrep' \
        '/usr/bin/lzfgrep' \
        '/usr/bin/lzless' \
        '/usr/bin/lzma' \
        '/usr/bin/lzmainfo' \
        '/usr/bin/lzmore' \
        '/usr/bin/pdb3' \
        '/usr/bin/pdb3.13' \
        '/usr/bin/pydoc3' \
        '/usr/bin/pydoc3.13' \
        '/usr/bin/pygettext3' \
        '/usr/bin/pygettext3.13' \
        '/usr/bin/unxz' \
        '/usr/bin/xzcat' \
        '/usr/bin/xzcmp' \
        '/usr/bin/xzdiff' \
        '/usr/bin/xzegrep' \
        '/usr/bin/xzfgrep' \
        '/usr/bin/xzgrep' \
        '/usr/bin/xzless' \
        '/usr/bin/xzmore' && \
    rm --recursive --force '/usr/share/zoneinfo'
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV CERTBOT_PUBLIC_EMAIL="" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="certbot" \
    HOMELAB_CONTAINER_VARIANT="default" \
    HOMELAB_HEALTHCHECK_URL="" \
    PATH="/usr/bin:/bin:${PATH}" \
    TZ="UTC" \
    WEBSUPPORT_API_KEY="" \
    WEBSUPPORT_API_SECRET="" \
    WEBSUPPORT_SERVICE_ID=""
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
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'file:///homelab/tmpfs/status.txt', body: \"started\\n\"}", "--endpoint", "{url: 'process:///supercronic'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
