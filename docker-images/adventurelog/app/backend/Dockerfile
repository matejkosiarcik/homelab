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
COPY ./docker-images/adventurelog/app/backend/entrypoint/Cargo.toml ./docker-images/adventurelog/app/backend/entrypoint/Cargo.lock /workdir/adventurelog/app/backend/entrypoint/
WORKDIR /workdir/adventurelog/app/backend/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/adventurelog/app/backend/entrypoint/main.rs ./docker-images/adventurelog/app/backend/entrypoint/utils.rs /workdir/adventurelog/app/backend/entrypoint/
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
COPY ./docker-images/adventurelog/app/backend/entrypoint/main.go ./docker-images/adventurelog/app/backend/entrypoint/go.mod ./docker-images/adventurelog/app/backend/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### App ###

FROM ghcr.io/seanmorley15/adventurelog-backend:v0.14.0@sha256:741a11ab16f53de555149f9750178873dd75b5ff1cb189fc6d55b577f26fbdc6 AS adventurelog_backend
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_apache_user_setup_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_apache_user_setup_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        moreutils && \
    rm -rf /var/lib/apt/lists/* && \
    sed --regexp-extended 's~^command=/usr/sbin/cron .+~command=supercronic /homelab/crontab.cron~' <'/etc/supervisor/conf.d/supervisord.conf' | sponge '/etc/supervisor/conf.d/supervisord.conf'

### Nginx config ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS nginxfmt
USER root
WORKDIR /workdir
COPY --from=component_nginxfmt /output/python-vendor/ /workdir/python-vendor/
ENV PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY --from=adventurelog_backend /etc/nginx/nginx.conf /output/
RUN nginxfmt '/output/nginx.conf'

FROM adventurelog_backend AS nginx_config_final
USER root
WORKDIR /workdir
COPY --from=nginxfmt /output/nginx.conf /etc/nginx/
RUN --network=none /usr/sbin/nginx -t -q && \
    mkdir -p '/output' && \
    cp -a '/etc/nginx/nginx.conf' '/output/nginx.conf'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./docker-images/adventurelog/app/backend/crontab.cron /homelab/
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
COPY --from=nginx_config_final --chown=0:0 /output/nginx.conf /output/etc/nginx/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/supervisor/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_supercronic --chown=0:0 --chmod=0111 /output/supercronic /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/etc/supervisor/conf.d/
COPY --from=adventurelog_backend --chown=homelab:homelab /etc/supervisor/conf.d/ /output/etc/supervisor/conf.d/

### Final ###

FROM ghcr.io/seanmorley15/adventurelog-backend:v0.14.0@sha256:741a11ab16f53de555149f9750178873dd75b5ff1cb189fc6d55b577f26fbdc6 AS final
USER root
RUN --mount=type=bind,from=prefinal,source=/etc/passwd,target=/etc/passwd,readonly \
    --mount=type=bind,from=prefinal,source=/etc/group,target=/etc/group,readonly \
    rm -rf '/usr/share/zoneinfo' && \
    ln -sf '/run/supervisord.pid' '/code/supervisord.pid' && \
    ln -sf '/run/supervisord.log' '/code/supervisord.log' && \
    ln -sf '/run/scheduler.log' '/code/scheduler.log' && \
    chown -R homelab:homelab '/code' '/var/log/nginx'
COPY --from=prefinal /output/ /
ENV DEBUG="False" \
    DISABLE_REGISTRATION="True" \
    DJANGO_ADMIN_PASSWORD="" \
    DJANGO_ADMIN_USERNAME="admin" \
    EMAIL_BACKEND="email" \
    EMAIL_HOST="smtp4dev.matejhome.com" \
    EMAIL_PORT="25" \
    EMAIL_USE_SSL="False" \
    EMAIL_USE_TLS="False" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="adventurelog" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin:${PATH}" \
    PGDATABASE="database" \
    PGHOST="postgis" \
    PGPASSWORD="" \
    PGSSLCERT="/homelab/certs/postgres-client/postgres-client.crt" \
    PGSSLKEY="/homelab/certs/postgres-client/postgres-client.key" \
    PGSSLMODE="verify-full" \
    PGSSLROOTCERT="/homelab/certs/postgres-server/postgres.crt" \
    PGUSER="postgres" \
    SECRET_KEY="" \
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
# Startup period a bit longer for initial migration - downloads stuff from github and sets up locations database
HEALTHCHECK --interval=10s --start-period=3m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8000'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
