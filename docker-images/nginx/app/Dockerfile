# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS user_setup
USER root
WORKDIR /workdir
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### Empty directory ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d' && \
    touch '/output/empty.htpasswd'

### Build config ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS gitconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_gitconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_gitconfig_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    printf '' >'/root/.gitconfig'
# TODO: Re-enable cache below
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN printf '' >/root/.gitconfig && \
#     { curl --fail --silent 'https://gitcache-github.matejhome.com' || exit 0; } && \
#     git config --global 'url.https://gitcache-github.matejhome.com/.insteadOf' 'https://github.com/'
RUN mkdir --parents '/output' && \
    cp --archive '/root/.gitconfig' '/output/.gitconfig'

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS npmconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_npmconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_npmconfig_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./docker-images/.shared/npmrc /root/.npmrc
# TODO: Re-enable cache below:
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN { curl --fail --silent https://npmcache.matejhome.com || exit 0; } && \
#     npm config set proxy https://npmcache.matejhome.com && \
#     npm config set https-proxy https://npmcache.matejhome.com
RUN mkdir --parents '/output' && \
    cp --archive '/root/.npmrc' '/output/.npmrc'

### Dependencies ###

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS yq
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_yq_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_yq_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        jq python3 python3-pip >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./docker-images/.shared/dependencies/yq/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'
ENV PATH="/output/python-vendor/bin:${PATH}" \
    PYTHONPATH="/output/python-vendor"

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS jinja
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_jinja_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_jinja_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        jq python3 python3-pip >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./docker-images/.shared/dependencies/jinja/requirements.txt /workdir/
COPY ./docker-images/.shared/jinja-utils/custom_filters.py /output/python-vendor/custom_filters.py
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'
ENV PATH="/output/python-vendor/bin:${PATH}" \
    PYTHONPATH="/output/python-vendor"

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS envsubst_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_envsubst_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_envsubst_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./docker-images/.shared/dependencies/envsubst/go.mod /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    retry --times=3 -- go mod download
# hadolint ignore=DL3062 # False positive - a specific version is used
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    envsubst_version="$(awk '$2 == "github.com/a8m/envsubst" { print $3 }' '/workdir/go.mod')" && \
    test -n "${envsubst_version}" && \
    CGO_ENABLED='0' GOOS='linux' go install -installsuffix cgo -ldflags='-s -w -buildid=' -buildvcs=false -trimpath "github.com/a8m/envsubst/cmd/envsubst@${envsubst_version}" && \
    strip --strip-all --remove-section='.comment' '/go/bin/envsubst' && \
    mkdir --parents '/output' && \
    mv '/go/bin/envsubst' '/output/envsubst' && \
    chmod 0111 '/output/envsubst'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/envsubst'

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
COPY ./docker-images/nginx/app/entrypoint/Cargo.toml ./docker-images/nginx/app/entrypoint/Cargo.lock /workdir/nginx/app/entrypoint/
WORKDIR /workdir/nginx/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/nginx/app/entrypoint/main.rs ./docker-images/nginx/app/entrypoint/utils.rs /workdir/nginx/app/entrypoint/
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

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS entrypoint_go_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./docker-images/.shared/entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/nginx/app/entrypoint/main.go ./docker-images/nginx/app/entrypoint/go.mod ./docker-images/nginx/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    retry --times=3 -- go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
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

### Certificate watcher ###

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS inotifywait_package
USER root
WORKDIR /workdir
RUN apk add --no-cache inotify-tools && \
    mkdir -p '/output/usr/bin' '/output/usr/lib' '/output/lib' && \
    cp -L '/usr/bin/inotifywait' '/output/usr/bin/inotifywait' && \
    cp -L '/usr/lib/libinotifytools.so.0' '/output/usr/lib/libinotifytools.so.0' && \
    cp -L /lib/ld-musl-*.so.1 '/output/lib/'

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
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/nginx/app/gitman.yml /workdir/
COPY --from=gitconfig /output/.gitconfig /root/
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
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/usr/sbin/nginx' --pie

### Nginx config ###

FROM yq AS nginx_config_data
USER root
WORKDIR /workdir
ARG HOMELAB_APP_TYPE=".template" \
    HOMELAB_ENV="dev"
COPY ./docker-compose/${HOMELAB_APP_TYPE}/config.yml /workdir/
COPY ./docker-images/apache/app/errors/src/_data/errors.yml /workdir/
# hadolint ignore=SC2016
RUN yq --arg homelab_env "${HOMELAB_ENV}" \
        '.nginx.routes |= map(select(.env == null or .env == $homelab_env) | del(.env))' \
        'config.yml' >'config.json' && \
    yq '.' 'errors.yml' >'errors.json' && \
    jq --arg app_type "${HOMELAB_APP_TYPE}" --slurpfile errors 'errors.json' \
        '. + {app_type: $app_type, error_pages: $errors[0]}' 'config.json' >'/workdir/config-with-errors.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/config-with-errors.json' '/output/config.json'

FROM jinja AS nginx_config_jinja
USER root
WORKDIR /workdir
COPY --from=nginx_config_data /output/config.json /workdir/
COPY ./docker-images/nginx/app/nginx.conf.j2 /workdir/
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
COPY ./docker-images/nginx/app/nginxfmt/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/workdir/python-vendor'
ENV PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY --from=nginx_config_jinja /output/nginx.conf /output/
RUN nginxfmt '/output/nginx.conf'

FROM nginx_build AS nginx_config_final
USER root
WORKDIR /workdir
SHELL [ "/bin/ash", "-o", "pipefail", "-c" ]
COPY --from=nginxfmt /output/nginx.conf /output/
COPY --from=envsubst_build /output/envsubst /usr/bin/envsubst
RUN --network=none mkdir -p '/tmp/nginx' '/homelab/certs/letsencrypt' '/homelab/run/nginx-status-socket' && \
    openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' -keyout '/homelab/certs/letsencrypt/privkey.pem' -out '/homelab/certs/letsencrypt/fullchain.pem' && \
    upstream_basic_auth="$(printf 'admin:example' | base64 | tr -d '\n')" && \
    HOMELAB_NGINX_EXTERNAL_HOST='localhost' HOMELAB_NGINX_HTTP_EXTERNAL_HOST='localhost' HOMELAB_NGINX_HTTPS_PORT='443' HOMELAB_NGINX_FORCE_HTTP='0' HOMELAB_UPSTREAM_BASIC_AUTH="${upstream_basic_auth}" envsubst -no-digit -no-unset -no-empty -i '/output/nginx.conf' -o '/tmp/nginx/nginx.conf' && \
    '/output/usr/sbin/nginx' -t -q -c '/tmp/nginx/nginx.conf'

### Error pages ###

FROM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS errors_build
USER root
WORKDIR /workdir
COPY --from=npmconfig /output/.npmrc /root/
COPY ./docker-images/apache/app/errors/package-lock.json ./docker-images/apache/app/errors/package.json /workdir/
# TODO: Remove the wasm workaround after decommisioning Odroid H3 server
# hadolint ignore=DL3016 # The version is read from the locked rolldown dependency
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_nodejs_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline && \
    if [ "$(uname --machine)" = 'x86_64' ] && ! grep --quiet --word-regexp 'avx2' '/proc/cpuinfo'; then \
        rolldown_version="$(node --print 'require("./node_modules/rolldown/package.json").version')" && \
        printf '%s\n' "Detected an x86_64 CPU without AVX2; using Rolldown ${rolldown_version}'s WASM binding." && \
        tmpdir="$(mktemp --directory)" && \
        npm install --prefix "${tmpdir}" --no-save --package-lock=false --ignore-scripts --no-audit --no-fund --loglevel=error --force "@rolldown/binding-wasm32-wasi@${rolldown_version}" && \
        copy_missing() { \
            source_dir="$1"; \
            relative_dir="${source_dir#"${tmpdir}/node_modules/"}"; \
            target_dir="./node_modules/${relative_dir}"; \
            if [ ! -e "${target_dir}" ]; then \
                mkdir --parents "$(dirname "${target_dir}")" && \
                cp --recursive "${source_dir}" "${target_dir}" && \
            true; fi; \
        }; \
        for source_dir in "${tmpdir}"/node_modules/*; do \
            if [ ! -d "${source_dir}" ]; then \
                continue && \
            true; fi && \
            case "$(basename "${source_dir}")" in \
                @*) for scoped_dir in "${source_dir}"/*; do \
                    if [ -d "${scoped_dir}" ]; then \
                        copy_missing "${scoped_dir}" && \
                    true; fi && \
                true; done ;; \
                *) copy_missing "${source_dir}" ;; \
            esac && \
        true; done && \
        rm --recursive --force "${tmpdir}" && \
    true; fi
COPY ./docker-images/apache/app/errors/eleventy.config.js ./docker-images/apache/app/errors/postcss.config.js ./docker-images/apache/app/errors/terser.json ./docker-images/apache/app/errors/vite.config.ts ./docker-images/apache/app/errors/tsconfig.json /workdir/
COPY ./docker-images/apache/app/errors/src/ /workdir/src/
COPY ./docker-images/.shared/html-errors/_includes/ /workdir/src/_includes/
RUN if [ "$(uname --machine)" = 'x86_64' ] && ! grep --quiet --word-regexp 'avx2' '/proc/cpuinfo'; then \
        NAPI_RS_FORCE_WASI=error npm run build:docker && \
    true; else \
        npm run build:docker && \
    true; fi && \
    npx modclean --patterns default:safe --run --error-halt && \
    npx node-prune && \
    npm prune --production && \
    mkdir --parents '/output/dist' && \
    cp --archive '/workdir/dist/out' '/output/dist/'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/run/nginx-status-socket/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/users/
COPY --from=empty_dir --chown=homelab:homelab --chmod=0400 /output/empty.htpasswd /homelab/users/empty.htpasswd
COPY --from=empty_dir --chown=homelab:homelab --chmod=0400 /output/empty.htpasswd /homelab/users/prometheus.htpasswd
COPY --from=empty_dir --chown=homelab:homelab --chmod=0400 /output/empty.htpasswd /homelab/users/users-viewers.htpasswd
COPY --from=empty_dir --chown=homelab:homelab --chmod=0400 /output/empty.htpasswd /homelab/users/users-admins.htpasswd
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/healthcheck/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/www/.nginx/errors/
COPY --from=errors_build --chown=homelab:homelab /output/dist/out/ /homelab/www/.nginx/errors/
COPY --chown=homelab:homelab --chmod=0400 ./docker-images/nginx/app/index.html /homelab/www/.nginx/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=empty_dir --chown=0:0 --chmod=1777 /output/empty.d/ /output/tmp/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/tmp/nginx/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=inotifywait_package --chown=0:0 /output/ /output/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/nginx/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/sbin/
COPY --from=nginx_build --chown=0:0 --chmod=0111 /output/usr/sbin/nginx /output/usr/sbin/
COPY --from=nginx_config_final --chown=0:0 --chmod=0444 /output/nginx.conf /output/etc/nginx/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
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
