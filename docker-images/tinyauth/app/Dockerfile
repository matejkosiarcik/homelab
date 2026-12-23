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
COPY ./docker-images/.shared/entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/.shared/entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/tinyauth/app/entrypoint/Cargo.toml ./docker-images/tinyauth/app/entrypoint/Cargo.lock /workdir/tinyauth/app/entrypoint/
WORKDIR /workdir/tinyauth/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/tinyauth/app/entrypoint/main.rs ./docker-images/tinyauth/app/entrypoint/utils.rs /workdir/tinyauth/app/entrypoint/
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
COPY ./docker-images/tinyauth/app/entrypoint/main.go ./docker-images/tinyauth/app/entrypoint/go.mod ./docker-images/tinyauth/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### App ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS tinyauth_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_tinyauth_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_tinyauth_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/tinyauth/app/gitman.yml /workdir/
COPY --from=component_gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch
WORKDIR /workdir/gitman-repositories/tinyauth
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow --tags origin; \
    else \
        retry --times=3 -- git fetch --tags origin; \
    fi && \
    tag="$(git tag --merged HEAD --list 'v[0-9]*' | grep --extended-regexp '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort --version-sort | tail --lines 1)" && \
    test -n "${tag}" && \
    git checkout --detach "${tag}" && \
    rm --recursive --force '/workdir/gitman-repositories/tinyauth/.git' && \
    mkdir --parents '/output' && \
    printf '%s\n' "${tag}" >'/output/tinyauth-version.txt' && \
    mv '/workdir/gitman-repositories/tinyauth' '/output/tinyauth'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS tinyauth_build_tweak_paths
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_tinyauth_tweak_paths_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_tinyauth_tweak_paths_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        moreutils perl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=tinyauth_gitman /output/tinyauth/ /workdir/tinyauth/
COPY ./docker-images/tinyauth/app/tweak-paths.sh /workdir/
WORKDIR /workdir/tinyauth
RUN sh '/workdir/tweak-paths.sh' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/tinyauth' '/output/'

FROM --platform=$BUILDPLATFORM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS tinyauth_frontend_build
USER root
WORKDIR /workdir/frontend
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_tinyauth_frontend_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_tinyauth_frontend_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_npmconfig /output/.npmrc /root/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_nodejs_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm install --global --no-audit --no-fund --no-progress --loglevel=error corepack && \
    corepack enable
COPY --from=tinyauth_build_tweak_paths /output/tinyauth/frontend/package.json /workdir/frontend/
RUN retry --times=3 -- corepack install
COPY --from=tinyauth_build_tweak_paths /output/tinyauth/frontend/pnpm-lock.yaml /output/tinyauth/frontend/pnpm-workspace.yaml /workdir/frontend/
RUN retry --times=3 -- corepack pnpm fetch
COPY --from=tinyauth_build_tweak_paths /output/tinyauth/frontend/ /workdir/frontend/
COPY ./docker-images/tinyauth/app/background-grey.svg /workdir/frontend/public/
RUN --network=none corepack pnpm install --offline --frozen-lockfile
RUN corepack pnpm run build --base=/tinyauth/ && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/frontend/dist' '/output/dist'

FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS tinyauth_build
USER root
WORKDIR /workdir
RUN apk add --no-cache grep binutils file
COPY --from=tinyauth_build_tweak_paths /output/tinyauth/ /workdir/
COPY --from=tinyauth_gitman /output/tinyauth-version.txt /workdir/
COPY --from=tinyauth_frontend_build /output/dist/ /workdir/internal/assets/dist/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    version="$(cat '/workdir/tinyauth-version.txt')" && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -installsuffix cgo -ldflags="-s -w -buildid= -X github.com/tinyauthapp/tinyauth/internal/model.Version=${version}" -buildvcs=false -trimpath -o '/output/tinyauth' './cmd/tinyauth' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/tinyauth' && \
    chmod 0111 '/output/tinyauth'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/tinyauth'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/data/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/healthcheck/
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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1777 /output/empty.d/ /output/tmp/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/ssl/certs/
COPY --from=component_ca_certificates --chown=0:0 --chmod=0444 /output/etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=tinyauth_build --chown=0:0 --chmod=0111 /output/tinyauth /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="tinyauth" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin" \
    RUNTIME_ENV="docker" \
    TINYAUTH_ANALYTICS_ENABLED="false" \
    TINYAUTH_AUTH_SECURECOOKIE="true" \
    TINYAUTH_AUTH_SESSIONEXPIRY="2592000" \
    TINYAUTH_AUTH_SUBDOMAINSENABLED="false" \
    TINYAUTH_AUTH_USERSFILE="/homelab/users/users.htpasswd" \
    TINYAUTH_DATABASE_PATH="/homelab/data/tinyauth.db" \
    TINYAUTH_LABELPROVIDER="none" \
    TINYAUTH_RESOURCES_PATH="/homelab/data/resources" \
    TINYAUTH_SERVER_PORT="3000" \
    TINYAUTH_UI_BACKGROUNDIMAGE="/tinyauth/background-grey.svg" \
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:3000/tinyauth/api/healthz'}", "--endpoint", "{url: 'cmd://tinyauth healthcheck'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
