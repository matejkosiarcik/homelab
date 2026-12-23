# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Source ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS bentopdf_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_bentopdf_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_bentopdf_gitman_aptlibcache \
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
WORKDIR /workdir/gitman-repositories/bentopdf
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow --tags origin; \
    else \
        retry --times=3 -- git fetch --tags origin; \
    fi && \
    tag="$(git tag --merged HEAD --list 'v*' | grep --extended-regexp '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort --version-sort | tail --lines 1)" && \
    test -n "${tag}" && \
    git checkout --detach "${tag}" && \
    rm --recursive --force '.git' && \
    mkdir --parents '/output' && \
    mv '/workdir/gitman-repositories/bentopdf' '/output/bentopdf'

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
COPY --from=repository_root ./docker-images/nginx/app/gitman.yml /workdir/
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
    rm --recursive --force '/workdir/gitman-repositories/nginx/.git' '/workdir/gitman-repositories/ngx_brotli/.git' '/workdir/gitman-repositories/ngx_zstd/.git' && \
    mkdir --parents '/output' && \
    mv '/workdir/gitman-repositories/nginx' '/output/nginx' && \
    mv '/workdir/gitman-repositories/ngx_brotli' '/output/ngx_brotli' && \
    mv '/workdir/gitman-repositories/ngx_zstd' '/output/ngx_zstd'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS nginx_build
USER root
WORKDIR /workdir/nginx
RUN apk add --no-cache grep \
        binutils brotli-dev brotli-static build-base ca-certificates file linux-headers openssl-dev openssl-libs-static pcre2-dev pcre2-static zlib-dev zlib-static zstd-dev zstd-static
COPY --from=nginx_gitman /output/nginx/ /workdir/nginx/
COPY --from=nginx_gitman /output/ngx_brotli/ /workdir/ngx_brotli/
COPY --from=nginx_gitman /output/ngx_zstd/ /workdir/ngx_zstd/
RUN mkdir -p '/workdir/ngx_brotli/deps/brotli/c/include' && \
    ln -s '/usr/include/brotli' '/workdir/ngx_brotli/deps/brotli/c/include/brotli' && \
    sh './auto/configure' \
        --prefix=/etc/nginx \
        --conf-path=/etc/nginx/nginx.conf \
        --sbin-path=/usr/sbin/nginx \
        --pid-path=/tmp/nginx.pid \
        --lock-path=/tmp/nginx.lock \
        --error-log-path=/dev/stderr \
        --http-log-path=/dev/stdout \
        --http-client-body-temp-path=/tmp/client_temp \
        --http-proxy-temp-path=/tmp/proxy_temp \
        --http-fastcgi-temp-path=/tmp/fastcgi_temp \
        --http-uwsgi-temp-path=/tmp/uwsgi_temp \
        --http-scgi-temp-path=/tmp/scgi_temp \
        --with-http_ssl_module \
        --with-http_v2_module \
        --with-http_v3_module \
        --with-http_gzip_static_module \
        --with-http_realip_module \
        --with-http_auth_request_module \
        --with-http_stub_status_module \
        --with-http_slice_module \
        --with-threads \
        --with-file-aio \
        --without-http_autoindex_module \
        --without-http_ssi_module \
        --without-http_memcached_module \
        --add-module=/workdir/ngx_brotli \
        --add-module=/workdir/ngx_zstd \
        --with-cc-opt='-Os -fPIE -fstack-protector-strong -D_FORTIFY_SOURCE=2 -ffunction-sections -fdata-sections' \
        --with-ld-opt='-static-pie -Wl,-z,relro,-z,now,-z,noexecstack,--gc-sections' && \
    make -j"$(nproc)" && \
    mkdir -p '/output/usr/sbin' '/output/etc/nginx' '/output/etc/ssl/certs' && \
    cp 'objs/nginx' '/output/usr/sbin/nginx' && \
    cp 'conf/mime.types' '/output/etc/nginx/mime.types' && \
    cp '/etc/ssl/certs/ca-certificates.crt' '/output/etc/ssl/certs/ca-certificates.crt' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/usr/sbin/nginx' && \
    chmod 0111 '/output/usr/sbin/nginx'
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/usr/sbin/nginx' --pie

### Application build ###

FROM --platform=$BUILDPLATFORM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS app_build
USER root
WORKDIR /workdir/bentopdf
COPY --from=component_npmconfig /output/.npmrc /root/.npmrc
COPY --from=bentopdf_gitman /output/bentopdf/package.json /output/bentopdf/package-lock.json /workdir/bentopdf/
COPY --from=bentopdf_gitman /output/bentopdf/vendor/ /workdir/bentopdf/vendor/
ENV HUSKY="0" \
    SIMPLE_MODE="true" \
    DISABLE_GITHUB_STARS="true" \
    NODE_OPTIONS="--max-old-space-size=3072" \
    ALLOW_INDEXING="false"
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_nodejs_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline
COPY --from=bentopdf_gitman /output/bentopdf/ /workdir/bentopdf/
ARG HOMELAB_APP_EXTERNAL_URL="https://bentopdf.localhost:8443"
ENV SITE_URL="${HOMELAB_APP_EXTERNAL_URL}"
COPY ./compress-zstd.mjs /workdir/compress-zstd.mjs
RUN npm run build:all && \
    node '/workdir/compress-zstd.mjs' '/workdir/bentopdf/dist' && \
    for file in '/workdir/bentopdf/dist/CHANGELOG.md' '/workdir/bentopdf/dist/.well-known/funding-manifest-urls' '/workdir/bentopdf/dist/_headers' '/workdir/bentopdf/dist/funding.json'; do \
        rm --force "$file" "$file.br" "$file.gz" "$file.zst"; \
    done && \
    find '/workdir/bentopdf/dist' -type f \( -name '*.d.ts' -o -name '*.d.mts' -o -name '*.js.map' -o -name '*.mjs.map' -o -name '*.css.map' \) \
        -exec sh -c 'for file do rm --force "$file" "$file.br" "$file.gz" "$file.zst"; done' sh {} + && \
    mkdir --parents '/output/bentopdf' && \
    cp --archive '/workdir/bentopdf/dist' '/workdir/bentopdf/nginx.conf' '/workdir/bentopdf/security-headers.conf' '/workdir/bentopdf/security-headers-docs.conf' '/output/bentopdf/'

### Entrypoint ###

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
RUN --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=/workdir/.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### Healthcheck ###

### Nginx config ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS nginx_config
USER root
WORKDIR /workdir
COPY --from=bentopdf_gitman /output/bentopdf/nginx.conf /workdir/
COPY --from=app_build /output/bentopdf/security-headers.conf /output/bentopdf/security-headers-docs.conf /output/
COPY ./nginx/nginx-homelab.conf /output/
RUN test "$(grep --count '^http {$' './nginx.conf')" = '1' && \
    sed '\~^http {$~a\    include /etc/nginx/nginx-homelab.conf;' './nginx.conf' >'/output/nginx.conf'

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS nginxfmt
USER root
WORKDIR /workdir
COPY --from=component_nginxfmt /output/python-vendor/ /workdir/python-vendor/
ENV PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY --from=nginx_config /output/ /output/
RUN nginxfmt /output/*.conf

FROM nginx_build AS nginx_config_final
USER root
WORKDIR /workdir
COPY --from=nginxfmt /output/ /etc/nginx/
COPY --from=nginx_build /output/etc/nginx/mime.types /etc/nginx/
RUN --network=none mkdir -p '/etc/nginx/tmp' && \
    '/output/usr/sbin/nginx' -t -q -c '/etc/nginx/nginx.conf' && \
    cp -a /etc/nginx/*.conf '/output/'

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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/nginx/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/nginx/tmp/
COPY --from=nginx_build --chown=0:0 --chmod=0444 /output/etc/nginx/mime.types /output/etc/nginx/
COPY --from=nginx_build --chown=0:0 --chmod=0444 /output/etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/sbin/
COPY --from=nginx_build --chown=0:0 --chmod=0111 /output/usr/sbin/nginx /output/usr/sbin/
COPY --from=nginx_config_final --chown=0:0 --chmod=0444 /output/*.conf /output/etc/nginx/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --from=app_build --chown=homelab:homelab /output/bentopdf/dist/ /output/usr/share/nginx/html/

### Final ###

FROM scratch AS final
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="bentopdf" \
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
    org.opencontainers.image.licenses="AGPL-3.0-only" \
    org.opencontainers.image.revision="${LABEL_REVISION}" \
    org.opencontainers.image.source="https://github.com/matejkosiarcik/homelab" \
    org.opencontainers.image.title="${HOMELAB_APP_SHORTNAME}" \
    org.opencontainers.image.vendor="Matej Kosiarcik" \
    org.opencontainers.image.version="1.0.0"
USER homelab:homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8080'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
