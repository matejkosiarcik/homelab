# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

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

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
# NOTE: Dawarich requires full timezones info
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo' && \
    cp -a '/usr/share/zoneinfo/.' '/output/usr/share/zoneinfo/'

### App ###

FROM freikin/dawarich:1.26.1@sha256:a954e5b3a8a47dfe5ddc28cce8a840ae02cdd16ceda399ec0ad26366bfb6d737 AS app
USER root
WORKDIR /var/app
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_dawarich_app_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_dawarich_app_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV BUNDLE_CACHE_PATH="/workdir/bundle-cache"
RUN mkdir -p '/output/original/var/app/db' && \
    cp -R '/var/app/db/.' '/output/original/var/app/db' && \
    rm -rf '/var/app/db' && \
    bundle config set --local without 'test' && \
    bundle config set --local with 'development' && \
    bundle add 'prometheus_exporter' --skip-install
# The upstream image strips archives for installed gems, so let Bundler fetch them again
RUN bundle cache --no-install --all-platforms
RUN --network=none bundle install --local && \
    bundle exec 'foreman' --version && \
    bundle exec 'prometheus_exporter' --help >'/dev/null' && \
    find "${BUNDLE_PATH}/ruby" -path '*/cache/*.gem' -type f -delete && \
    rm -rf './tmp/cache' && \
    mkdir -p '/output/var' && \
    cp -a '/var/app' '/output/var/'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/original/
COPY --from=app --chown=homelab:homelab /output/original/ /homelab/original/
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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/var/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=app /usr/local/bundle/ /output/usr/local/bundle/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --chown=homelab:homelab --chmod=0400 ./redis_tls.rb /output/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/var/app/
COPY --from=app --chown=homelab:homelab /output/var/app/ /output/var/app/

### Final ###

FROM freikin/dawarich:1.26.1@sha256:a954e5b3a8a47dfe5ddc28cce8a840ae02cdd16ceda399ec0ad26366bfb6d737 AS final
USER root
RUN rm -rf '/usr/share/zoneinfo' '/var/app'
COPY --from=prefinal /output/ /
ENV APPLICATION_HOSTS="localhost,::1,127.0.0.1" \
    APPLICATION_PROTOCOL="http" \
    BACKGROUND_PROCESSING_CONCURRENCY="1" \
    BUNDLE_GEMFILE="/var/app/Gemfile" \
    DATABASE_HOST="postgis" \
    DATABASE_NAME="database" \
    DATABASE_PASSWORD="" \
    DATABASE_PORT="5432" \
    DATABASE_USERNAME="postgres" \
    DISABLE_TELEMETRY="true" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="dawarich" \
    HOMELAB_CONTAINER_VARIANT="default" \
    MIN_MINUTES_SPENT_IN_CITY="60" \
    PATH="/usr/bin:/bin:${PATH}" \
    PGSSLCERT="/homelab/certs/postgres-client/postgres-client.crt" \
    PGSSLKEY="/homelab/certs/postgres-client/postgres-client.key" \
    PGSSLMODE="verify-full" \
    PGSSLROOTCERT="/homelab/certs/postgres-server/postgres.crt" \
    PROMETHEUS_EXPORTER_ENABLED="true" \
    PROMETHEUS_EXPORTER_HOST="0.0.0.0" \
    PROMETHEUS_EXPORTER_PORT="9394" \
    RAILS_ENV="production" \
    RAILS_LOG_TO_STDOUT="true" \
    RUBYOPT="-rbundler/setup -r/homelab/redis_tls.rb" \
    REDIS_PASSWORD="" \
    REDIS_URL="rediss://redis:6379" \
    SSL_CERT_FILE="/homelab/certs/redis-server/ca.crt" \
    SECRET_KEY_BASE="" \
    SELF_HOSTED="true" \
    SIDEKIQ_EMBEDDED="false" \
    STORE_GEODATA="true" \
    TIME_ZONE="Europe/Bratislava" \
    TZ="UTC" \
    WEB_CONCURRENCY="0" \
    WEBUI_SECRET_KEY=""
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
# hadolint ignore=DL3025
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:3000/api/v1/health', bodyJSON: '.status == \"ok\"'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
