# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS user_setup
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

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir -p '/output/empty.d'

### Build config ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS gitconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_gitconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_gitconfig_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm -rf /var/lib/apt/lists/* && \
    printf '' >'/root/.gitconfig'
# TODO: Re-enable cache below
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN printf '' >/root/.gitconfig && \
#     { curl --fail --silent 'https://gitcache-github.matejhome.com' || exit 0; } && \
#     git config --global 'url.https://gitcache-github.matejhome.com/.insteadOf' 'https://github.com/'
RUN mkdir -p '/output' && \
    cp -a '/root/.gitconfig' '/output/.gitconfig'

### Source ###

FROM --platform=$BUILDPLATFORM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM --platform=$BUILDPLATFORM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS bentopdf_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_bentopdf_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_bentopdf_gitman_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/bentopdf/app/gitman.yml /workdir/
COPY --from=gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch
WORKDIR /workdir/gitman-repositories/bentopdf
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow --tags origin; \
    else \
        retry --times=3 -- git fetch --tags origin; \
    fi && \
    tag="$(git tag --merged HEAD --list 'v*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n 1)" && \
    test -n "${tag}" && \
    git checkout --detach "${tag}" && \
    rm -rf '.git' && \
    mkdir -p '/output' && \
    mv '/workdir/gitman-repositories/bentopdf' '/output/bentopdf'

### Nginx ###

FROM --platform=$BUILDPLATFORM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS nginx_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_nginx_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_nginx_gitman_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/bentopdf/app/nginx/gitman.yml /workdir/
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
    tag="$(git tag --merged HEAD --list 'release-*' | grep -E '^release-[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n 1)" && \
    test -n "${tag}" && \
    git checkout --detach "${tag}" && \
    rm -rf '/workdir/gitman-repositories/nginx/.git' '/workdir/gitman-repositories/ngx_brotli/.git' '/workdir/gitman-repositories/ngx_zstd/.git' && \
    mkdir -p '/output' && \
    mv '/workdir/gitman-repositories/nginx' '/output/nginx' && \
    mv '/workdir/gitman-repositories/ngx_brotli' '/output/ngx_brotli' && \
    mv '/workdir/gitman-repositories/ngx_zstd' '/output/ngx_zstd'

FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS nginx_build
USER root
WORKDIR /workdir/nginx
RUN apk add --no-cache \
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
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/usr/sbin/nginx' && \
    readelf -hW '/output/usr/sbin/nginx' >'/tmp/elf-header' && \
    grep -Eq 'Type:[[:space:]]+DYN([[:space:]]|$)' '/tmp/elf-header'

### Nginx config ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS nginx_config
USER root
WORKDIR /workdir
COPY --from=bentopdf_gitman /output/bentopdf/nginx.conf /workdir/nginx.conf
RUN test "$(grep -c '^http {$' nginx.conf)" = '1' && \
    mkdir -p '/output' && \
    sed '\~^http {$~a\    include /etc/nginx/nginx-homelab.conf;' './nginx.conf' >'/output/nginx.conf'

### Application build ###

FROM --platform=$BUILDPLATFORM node:26.14.0-slim@sha256:0266f6c9d930c7e62881a56f737231ea23fc02b0e96703da0784a09032f71389 AS app_build
USER root
WORKDIR /workdir/bentopdf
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
ARG HOMELAB_APP_EXTERNAL_URL="https://bentopdf.localhost"
ENV SITE_URL="${HOMELAB_APP_EXTERNAL_URL}"
COPY ./docker-images/bentopdf/app/compress-zstd.mjs /workdir/compress-zstd.mjs
RUN npm run build:all && \
    node '/workdir/compress-zstd.mjs' '/workdir/bentopdf/dist' && \
    for file in '/workdir/bentopdf/dist/CHANGELOG.md' '/workdir/bentopdf/dist/.well-known/funding-manifest-urls' '/workdir/bentopdf/dist/_headers' '/workdir/bentopdf/dist/funding.json'; do \
        rm -f "$file" "$file.br" "$file.gz" "$file.zst"; \
    done && \
    find '/workdir/bentopdf/dist' -type f \( -name '*.d.ts' -o -name '*.d.mts' -o -name '*.js.map' -o -name '*.mjs.map' -o -name '*.css.map' \) \
        -exec sh -c 'for file do rm -f "$file" "$file.br" "$file.gz" "$file.zst"; done' sh {} + && \
    mkdir -p '/output/bentopdf' && \
    cp -a '/workdir/bentopdf/dist' '/workdir/bentopdf/nginx.conf' '/workdir/bentopdf/security-headers.conf' '/workdir/bentopdf/security-headers-docs.conf' '/output/bentopdf/'

### Entrypoint ###

FROM golang:1.27.5-alpine@sha256:373193bcdbf03ded14f4fce730caddd5fd877bebf719d7829c50a75589e45c8d AS entrypoint_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN apk add --no-cache binutils file
COPY ./docker-images/.shared/entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/bentopdf/app/entrypoint/main.go ./docker-images/bentopdf/app/entrypoint/go.mod ./docker-images/bentopdf/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### Healthcheck ###

FROM golang:1.27.5-alpine@sha256:373193bcdbf03ded14f4fce730caddd5fd877bebf719d7829c50a75589e45c8d AS healthcheck_build
USER root
WORKDIR /workdir
RUN apk add --no-cache binutils file
COPY ./docker-images/.shared/healthcheck/main.go ./docker-images/.shared/healthcheck/go.mod ./docker-images/.shared/healthcheck/go.sum /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/healthcheck' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/healthcheck' && \
    chmod 0111 '/output/healthcheck'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/healthcheck'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=entrypoint_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/nginx/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/nginx/tmp/
COPY --from=bentopdf_gitman --chown=0:0 --chmod=0444 /output/bentopdf/nginx.conf /output/etc/nginx/
COPY --chown=0:0 --chmod=0444 ./docker-images/bentopdf/app/nginx-homelab.conf /output/etc/nginx/
COPY --from=nginx_config --chown=0:0 --chmod=0444 /output/nginx.conf /output/etc/nginx/
COPY --from=app_build --chown=0:0 --chmod=0444 /output/bentopdf/security-headers.conf /output/bentopdf/security-headers-docs.conf /output/etc/nginx/
COPY --from=nginx_build --chown=0:0 --chmod=0444 /output/etc/nginx/mime.types /output/etc/nginx/
COPY --from=nginx_build --chown=0:0 --chmod=0444 /output/etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/sbin/
COPY --from=nginx_build --chown=0:0 --chmod=0111 /output/usr/sbin/nginx /output/usr/sbin/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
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
USER homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8080'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
