# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS user_setup
USER root
WORKDIR /workdir
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### Empty directory and empty file ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir --parents '/output' && \
    touch '/output/empty.txt'

### Build config ###

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS gitconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_gitconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_gitconfig_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    printf '' >'/root/.gitconfig'
# TODO: Re-enable cache below:
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN printf '' >/root/.gitconfig && \
#     { curl --fail --silent 'https://gitcache-github.matejhome.com' || exit 0; } && \
#     git config --global 'url.https://gitcache-github.matejhome.com/.insteadOf' 'https://github.com/'
RUN mkdir --parents '/output' && \
    cp --archive '/root/.gitconfig' '/output/.gitconfig'

FROM node:26.15.0-slim@sha256:d1bc497dd8ceb2b022365a924f667bca16d1cfe64079911ede70f426a8346818 AS npmconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_npmconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_npmconfig_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    touch '/root/.npmrc'
# TODO: Re-enable cache below:
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN touch '/root/.npmrc' && \
#     { curl --fail --silent https://npmcache.matejhome.com || exit 0; } && \
#     npm config set proxy https://npmcache.matejhome.com && \
#     npm config set https-proxy https://npmcache.matejhome.com
RUN mkdir --parents '/output' && \
    cp --archive '/root/.npmrc' '/output/.npmrc'

### Dependencies ###

FROM python:3.15.3-slim@sha256:b70a7fb3e60ceaf202ec9643be7d05cfddd334840ec58c54cda64242d743e41d AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM python:3.15.3-slim@sha256:b70a7fb3e60ceaf202ec9643be7d05cfddd334840ec58c54cda64242d743e41d AS supercronic_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_supercronic_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_supercronic_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/.shared/dependencies/supercronic/gitman.yml /workdir/
COPY --from=gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet && \
    find '.' -type d -name '.git' -prune -exec rm --recursive --force {} \; && \
    mkdir --parents '/output' && \
    mv '/workdir/gitman-repositories' '/output/gitman-repositories'

FROM golang:1.27.5-trixie@sha256:0927a69e8e51ee2a7c8a9eebd81faf0dc9b363f3192a7e84f8c9b41635565f3c AS supercronic_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_supercronic_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_supercronic_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=supercronic_gitman /output/gitman-repositories/supercronic/ ./supercronic/
WORKDIR /workdir/supercronic
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir --parents '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -installsuffix cgo -o '/output/supercronic' -ldflags='-s -w -buildid=' -buildvcs=false -trimpath && \
    strip --strip-all --remove-section='.comment' '/output/supercronic' && \
    chmod 0111 '/output/supercronic'
WORKDIR /workdir
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/supercronic'

FROM golang:1.27.5-alpine@sha256:5f45016684b61f62471a0fb44e9f5db16a4583df2cd2897c8e601123415c124d AS entrypoint_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN apk add --no-cache grep binutils file
COPY ./docker-images/.shared/entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/.shared/cron-utils/entrypoint/main.go ./docker-images/.shared/cron-utils/entrypoint/go.mod ./docker-images/.shared/cron-utils/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-trixie@sha256:0927a69e8e51ee2a7c8a9eebd81faf0dc9b363f3192a7e84f8c9b41635565f3c AS healthcheck_build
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

FROM node:26.15.0-slim@sha256:d1bc497dd8ceb2b022365a924f667bca16d1cfe64079911ede70f426a8346818 AS nodejs_main_build
USER root
WORKDIR /workdir
COPY ./docker-images/data-optimization/app/package-lock.json ./docker-images/data-optimization/app/package.json /workdir/
COPY --from=npmconfig /output/.npmrc /root/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_nodejs_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline
COPY ./docker-images/data-optimization/app/tsconfig.json /workdir/
COPY ./docker-images/data-optimization/app/src/ /workdir/src/
RUN npm run build && \
    npx modclean --patterns default:safe --run --error-halt && \
    npx node-prune && \
    npm prune --production && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/package.json' '/workdir/node_modules' '/workdir/dist' '/output/'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/
COPY --from=nodejs_main_build --chown=homelab:homelab --chmod=0444 /output/package.json /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/node_modules/
COPY --from=nodejs_main_build --chown=homelab:homelab /output/node_modules/ /homelab/node_modules/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/dist/
COPY --from=nodejs_main_build --chown=homelab:homelab /output/dist/ /homelab/dist/
COPY --chown=homelab:homelab --chmod=0555 ./docker-images/.shared/cron-utils/cron-wrapper.sh /homelab/
COPY --from=entrypoint_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/
COPY --chown=homelab:homelab --chmod=0444 ./docker-images/data-optimization/app/crontab.cron /homelab/
COPY --chown=homelab:homelab --chmod=0555 ./docker-images/data-optimization/app/main.sh /homelab/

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
COPY --from=supercronic_build --chown=0:0 --chmod=0111 /output/supercronic /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM node:26.15.0-slim@sha256:d1bc497dd8ceb2b022365a924f667bca16d1cfe64079911ede70f426a8346818 AS final
USER root
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_data_optimizer_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_data_optimizer_final_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ghostscript imagemagick jq libreoffice && \
    rm --recursive --force /var/lib/apt/lists/* && \
    rm --recursive --force '/usr/share/zoneinfo'
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="homepage-widgets" \
    HOMELAB_CONTAINER_VARIANT="default" \
    HOMELAB_CRON_SKIP_INITIAL="1" \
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
HEALTHCHECK --interval=10s --start-period=10m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'file:///homelab/tmpfs/status.txt', body: \"started\\n\"}", "--endpoint", "{url: 'process:///supercronic'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
