# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# checkov:skip=CKV_DOCKER_8: Must run as root initially, and the linuxserver.io image switches to nonroot after it starts

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS user_setup
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_speedtesttracker_user_setup_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_speedtesttracker_user_setup_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        moreutils && \
    rm -rf /var/lib/apt/lists/*
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
ARG GID=1000 \
    UID=1000
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
RUN sh '/workdir/create-user.sh' && \
    grep -E '^homelab:' <'/etc/group' | sed 's~^homelab~abc~' | sponge --append '/etc/group' && \
    grep -E '^homelab:' <'/etc/passwd' | sed 's~^homelab~abc~' | sponge --append '/etc/passwd' && \
    pwconv && \
    passwd --lock homelab && \
    passwd --lock abc

### BusyBox, empty directory, and empty file ###

FROM busybox:1.38.0-uclibc@sha256:b2e35951f72501f6a99f1bf45bcfe6d4795be08c518c2f97d0ed2fe776958a3b AS busybox
USER root
WORKDIR /workdir

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir -p '/output/empty.d'

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir -p '/output' && \
    touch '/output/empty.txt'

### Build config ###

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS gitconfig
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_gitconfig_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_gitconfig_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm -rf /var/lib/apt/lists/* && \
    printf '' >'/root/.gitconfig'
# TODO: Re-enable cache below:
# COPY ./docker-images/.shared/anticache.txt /workdir/
# RUN printf '' >/root/.gitconfig && \
#     { curl --fail --silent 'https://gitcache-github.matejhome.com' || exit 0; } && \
#     git config --global 'url.https://gitcache-github.matejhome.com/.insteadOf' 'https://github.com/'
RUN mkdir -p '/output' && \
    cp -a '/root/.gitconfig' '/output/.gitconfig'

### Dependencies ###

FROM golang:1.27.4-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS entrypoint_build
USER root
WORKDIR /workdir/docker-images/speedtesttracker/entrypoint
RUN apk add --no-cache binutils file
COPY ./docker-images/.shared/entrypoint-go/ /workdir/docker-images/.shared/entrypoint-go/
COPY ./docker-images/speedtesttracker/entrypoint/ /workdir/docker-images/speedtesttracker/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath . && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e AS supercronic_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_supercronic_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_supercronic_gitman_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/.shared/dependencies/supercronic/gitman.yml /workdir/
COPY --from=gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet && \
    find '.' -type d -name '.git' -prune -exec rm -rf {} \; && \
    mkdir -p '/output' && \
    mv '/workdir/gitman-repositories' '/output/gitman-repositories'

FROM golang:1.27.4-trixie@sha256:0265811751813d84b20ece57dc7af6c2f9832595c5e8dc3d138f05aca9f9bf28 AS supercronic_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_supercronic_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_supercronic_build_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        binutils file >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=supercronic_gitman /output/gitman-repositories/supercronic/ ./supercronic/
WORKDIR /workdir/supercronic
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -installsuffix cgo -o '/output/supercronic' -ldflags='-s -w -buildid=' -buildvcs=false -trimpath && \
    strip --strip-all --remove-section='.comment' '/output/supercronic' && \
    chmod 0111 '/output/supercronic'
WORKDIR /workdir
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/supercronic'

### App config ####

FROM golang:1.27.4-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS healthcheck_build
USER root
WORKDIR /workdir
RUN apk add --no-cache binutils file
COPY ./docker-images/.shared/healthcheck/main.go ./docker-images/.shared/healthcheck/go.mod ./docker-images/.shared/healthcheck/go.sum /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/healthcheck' -buildvcs=false -trimpath . && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/healthcheck' && \
    chmod 0111 '/output/healthcheck'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh './validate-executable.sh' '/output/healthcheck'

FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

### App config ###

FROM linuxserver/speedtest-tracker:1.15.3@sha256:7c5426f19e953185506b19199a3ffccfbece4a8412a48d8c5051e34d10080ba1 AS speedtesttracker_config
USER root
WORKDIR /workdir
RUN mkdir -p '/homelab/crontabs' && \
    { printf 'CRON_TZ=Europe/Bratislava\n' && cat '/etc/crontabs/abc'; } >'/homelab/crontabs/abc' && \
    mkdir -p '/output/crontabs' && \
    cp -a '/homelab/crontabs/abc' '/output/crontabs/abc'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/crontabs/
COPY --from=speedtesttracker_config --chown=homelab:homelab --chmod=0444 /output/crontabs/abc /homelab/crontabs/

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
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/s6-overlay/s6-rc.d/svc-cron/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=supercronic_build --chown=0:0 --chmod=0111 /output/supercronic /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --chown=homelab:homelab --chmod=0555 ./docker-images/speedtesttracker/cron-run.sh /output/etc/s6-overlay/s6-rc.d/svc-cron/run

### Final ###

FROM linuxserver/speedtest-tracker:1.15.3@sha256:7c5426f19e953185506b19199a3ffccfbece4a8412a48d8c5051e34d10080ba1 AS final
USER root
RUN --mount=type=bind,from=prefinal,source=/etc/passwd,target=/etc/passwd,readonly \
    --mount=type=bind,from=prefinal,source=/etc/group,target=/etc/group,readonly \
    rm -rf '/usr/share/zoneinfo' && \
    chown -R homelab:homelab '/app' '/config' '/etc/logrotate.d' '/etc/crontabs' '/var/lib/nginx' && \
    ln -sf '/config/database.sqlite' '/app/www/database/database.sqlite'
COPY --from=prefinal /output/ /
COPY --from=entrypoint_build --chown=0:0 --chmod=0100 /output/entrypoint /homelab/entrypoint
ARG GID=1000 \
    UID=1000
ENV ADMIN_EMAIL="" \
    ADMIN_NAME="" \
    ADMIN_PASSWORD="" \
    APP_KEY="" \
    APP_TIMEZONE="Etc/Utc" \
    CHART_DATETIME_FORMAT="d M H:i" \
    DASHBOARD_POLLING="5s" \
    DATETIME_FORMAT="Y-m-d (D) H:i:s" \
    DB_CONNECTION="sqlite" \
    DEFAULT_CHART_RANGE="week" \
    DISPLAY_TIMEZONE="Europe/Bratislava" \
    FORCE_HTTPS="true" \
    HOMELAB_CONTAINER_NAME="speedtesttracker" \
    HOMELAB_CONTAINER_VARIANT="default" \
    HOMELAB_HEALTHCHECK_URL="" \
    MAIL_FROM_ADDRESS="speedtesttracker@matejhome.com" \
    MAIL_FROM_NAME="Speedtest Tracker" \
    MAIL_HOST="smtp4dev.matejhome.com" \
    MAIL_MAILER="smtp" \
    MAIL_PASSWORD="" \
    MAIL_PORT="25" \
    MAIL_SCHEME="" \
    MAIL_USERNAME="" \
    NOTIFICATION_POLLING="5s" \
    PATH="/usr/bin:/bin:${PATH}" \
    PGID="${GID}" \
    PUBLIC_DASHBOARD="false" \
    PUID="${UID}" \
    RESULTS_POLLING="5s" \
    SPEEDTEST_SCHEDULE="15 * * * *" \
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
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:80/api/healthcheck', noRedirect: true}", "--endpoint", "{url: 'https://localhost:443/api/healthcheck', insecure: true}", "--endpoint", "{url: 'process:///supercronic'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
