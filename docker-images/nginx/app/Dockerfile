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

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS entrypoint_go_build
USER root
WORKDIR /workdir/build/service/entrypoint
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY --from=shared_utils ./entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./entrypoint/*.go ./entrypoint/go.mod ./entrypoint/go.sum /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go mod edit -replace=homelab/entrypointutils=/workdir/.shared/entrypoint-go-utils && \
    retry --times=3 -- go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### Nginx ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS nginx_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_nginx_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_nginx_gitman_aptlibcache \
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
    retry --times=3 -- gitman install --quiet --fetch
WORKDIR /workdir/gitman-repositories/nginx
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow --tags origin; \
    else \
        retry --times=3 -- git fetch --tags origin; \
    fi && \
    tag="$(git tag --merged HEAD --list 'release-*' | grep --extended-regexp '^release-[0-9]+\.[0-9]+\.[0-9]+$' | sort --version-sort | tail --lines 1)" && \
    test -n "${tag}" && \
    git checkout --detach "${tag}" && \
    rm --recursive --force '/workdir/gitman-repositories/nginx/.git' && \
    mkdir --parents '/output' && \
    mv '/workdir/gitman-repositories/nginx' '/output/nginx'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS nginx_build
USER root
WORKDIR /workdir/nginx
RUN apk add --no-cache grep \
        binutils build-base file linux-headers openssl openssl-dev openssl-libs-static pcre2-dev pcre2-static zlib-dev zlib-static
COPY --from=nginx_gitman /output/nginx/ /workdir/nginx/
RUN sh './auto/configure' \
        --prefix=/etc/nginx \
        --conf-path=/etc/nginx/nginx.conf \
        --sbin-path=/usr/sbin/nginx \
        --pid-path=/tmp/nginx/nginx.pid \
        --lock-path=/tmp/nginx/nginx.lock \
        --error-log-path=/dev/stderr \
        --http-log-path=/dev/stdout \
        --http-client-body-temp-path=/tmp/nginx/client_temp \
        --http-proxy-temp-path=/tmp/nginx/proxy_temp \
        --http-fastcgi-temp-path=/tmp/nginx/fastcgi_temp \
        --http-uwsgi-temp-path=/tmp/nginx/uwsgi_temp \
        --http-scgi-temp-path=/tmp/nginx/scgi_temp \
        --with-http_ssl_module \
        --with-http_v2_module \
        --with-http_auth_request_module \
        --with-http_stub_status_module \
        --without-http_autoindex_module \
        --without-http_ssi_module \
        --without-http_memcached_module \
        --with-cc-opt='-Os -fPIE -fstack-protector-strong -D_FORTIFY_SOURCE=2 -ffunction-sections -fdata-sections' \
        --with-ld-opt='-static-pie -Wl,-z,relro,-z,now,-z,noexecstack,--gc-sections' && \
    make -j"$(nproc)" && \
    mkdir -p '/output/usr/sbin' && \
    cp 'objs/nginx' '/output/usr/sbin/nginx' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/usr/sbin/nginx' && \
    chmod 0111 '/output/usr/sbin/nginx'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/usr/sbin/nginx' --pie

### Nginx config ###

FROM --platform=$BUILDPLATFORM component_yq AS nginx_config_data
USER root
WORKDIR /workdir
ARG HOMELAB_APP_TYPE=".template" \
    HOMELAB_ENV="dev"
COPY --from=repository_root ./docker-compose/${HOMELAB_APP_TYPE}/config.yml /workdir/
COPY --from=repository_root ./docker-images/.components/error-pages/src/_data/errors.yml /workdir/
# hadolint ignore=SC2016
RUN yq --arg homelab_env "${HOMELAB_ENV}" \
        '.nginx.routes |= map(select(.env == null or .env == $homelab_env) | del(.env))' \
        'config.yml' >'config.json' && \
    yq '.' 'errors.yml' >'errors.json' && \
    jq --arg app_type "${HOMELAB_APP_TYPE}" --slurpfile errors 'errors.json' \
        '. + {app_type: $app_type, error_pages: $errors[0]}' 'config.json' >'/workdir/config-with-errors.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/config-with-errors.json' '/output/config.json'

FROM --platform=$BUILDPLATFORM component_jinja AS nginx_config_jinja
USER root
WORKDIR /workdir
COPY --from=nginx_config_data /output/config.json /workdir/
COPY ./nginx.conf.j2 /workdir/
RUN jinja2 --strict --filter custom_filters './nginx.conf.j2' './config.json' --format json -o './nginx.conf' && \
    if grep --quiet --fixed-strings 'ERROR:' './nginx.conf' >'/dev/null' 2>&1; then \
        printf 'Nginx config is not valid:\n' >&2 && \
        cat './nginx.conf' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/nginx.conf' '/output/nginx.conf'

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS nginxfmt
USER root
WORKDIR /workdir
COPY --from=component_nginxfmt /output/python-vendor/ /workdir/python-vendor/
ENV PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY --from=nginx_config_jinja /output/nginx.conf /output/
RUN nginxfmt '/output/nginx.conf'

FROM nginx_build AS nginx_config_final
USER root
WORKDIR /workdir
SHELL [ "/bin/ash", "-o", "pipefail", "-c" ]
COPY --from=nginxfmt /output/nginx.conf /output/
COPY --from=component_envsubst /output/envsubst /usr/bin/envsubst
RUN --network=none mkdir -p '/tmp/nginx' '/homelab/certs/letsencrypt' '/homelab/run/nginx-status-socket' && \
    openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' -keyout '/homelab/certs/letsencrypt/privkey.pem' -out '/homelab/certs/letsencrypt/fullchain.pem' && \
    upstream_basic_auth="$(printf 'admin:example' | base64 | tr -d '\n')" && \
    HOMELAB_NGINX_EXTERNAL_HOST='localhost' HOMELAB_NGINX_HTTP_EXTERNAL_HOST='localhost' HOMELAB_NGINX_HTTPS_PORT='443' HOMELAB_NGINX_FORCE_HTTP='0' HOMELAB_UPSTREAM_BASIC_AUTH="${upstream_basic_auth}" envsubst -no-digit -no-unset -no-empty -i '/output/nginx.conf' -o '/tmp/nginx/nginx.conf' && \
    '/output/usr/sbin/nginx' -t -q -c '/tmp/nginx/nginx.conf'

### Error pages ###

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/run/nginx-status-socket/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/users/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=0400 /output/empty.txt /homelab/users/empty.htpasswd
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=0400 /output/empty.txt /homelab/users/prometheus.htpasswd
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=0400 /output/empty.txt /homelab/users/users-viewers.htpasswd
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=0400 /output/empty.txt /homelab/users/users-admins.htpasswd
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/healthcheck/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/www/.nginx/errors/
COPY --from=component_error_pages --chown=homelab:homelab /output/dist/out/ /homelab/www/.nginx/errors/
COPY --chown=homelab:homelab --chmod=0400 ./index.html /homelab/www/.nginx/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1777 /output/empty.d/ /output/tmp/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/tmp/nginx/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/nginx/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/sbin/
COPY --from=nginx_build --chown=0:0 --chmod=0111 /output/usr/sbin/nginx /output/usr/sbin/
COPY --from=nginx_config_final --chown=0:0 --chmod=0444 /output/nginx.conf /output/etc/nginx/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="nginx" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/sbin:/usr/bin:/bin" \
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://127.0.0.1:8082/__nginx_health'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
