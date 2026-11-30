# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### App ###

FROM freikin/dawarich:1.24.0@sha256:5634307e9c9a50abf86112dbda896ea20fc4116c51cf90e391b9c8633b563cf1 AS app
USER root
WORKDIR /homelab
# hadolint ignore=DL3003
RUN mkdir -p '/homelab/original/var/app/db' && \
    cp -R '/var/app/db/.' '/homelab/original/var/app/db' && \
    rm -rf '/var/app/db' && \
    cd '/var/app' && \
    (test -d '/var/app/vendor/bundle/ruby/4.0.0' || (printf 'Ruby directory not found.\n' >&2; exit 1)) && \
    export PATH="/var/app/vendor/bundle/ruby/4.0.0/bin:${PATH}" && \
    export BUNDLE_PATH="/var/app/vendor/bundle/ruby/4.0.0/gems" && \
    bundle config set --local without 'test' && \
    bundle config set --local with 'development' && \
    bundle add 'prometheus_exporter' --skip-install && \
    bundle install && \
    bundle exec 'foreman' --version && \
    bundle exec 'prometheus_exporter' --help >'/dev/null' && \
    find './vendor/bundle/ruby' -path '*.*.*/cache/*.gem' -prune -exec rm -rf {} \; && \
    rm -rf './tmp/cache'

### Healthcheck ###

FROM golang:1.27.4-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS healthcheck_build
USER root
WORKDIR /homelab
COPY ./docker-images/.shared/healthchecks/http-healthcheck/main.go ./docker-images/.shared/healthchecks/http-healthcheck/go.mod ./docker-images/.shared/healthchecks/http-healthcheck/go.sum /homelab/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    CGO_ENABLED=0 GOOS=linux go build -installsuffix cgo -o './healthcheck' .

### Users ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS user_setup
USER root
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
ARG GID=1000
ARG UID=1000
COPY ./docker-images/.shared/build-utils/create-user.sh /homelab/
RUN sh '/homelab/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### Timezone cleanup ###

FROM busybox:1.38.0-uclibc@sha256:b2e35951f72501f6a99f1bf45bcfe6d4795be08c518c2f97d0ed2fe776958a3b AS timezone_cleanup

### Timezone data ###

FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf AS tzdata
USER root
RUN apk add --no-cache tzdata && \
    mkdir -p '/homelab/zoneinfo/Etc' '/homelab/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/homelab/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/homelab/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/homelab/zoneinfo/Europe/'

### Prefinal ###

FROM scratch AS homelab_dir
WORKDIR /homelab
COPY ./docker-images/dawarich/entrypoint.sh /homelab/
COPY ./docker-images/.shared/entrypoint-utils/check-volume.sh /homelab/
COPY --from=app /homelab/original /homelab/original
COPY --from=healthcheck_build /homelab/healthcheck /homelab/bin/

FROM scratch AS prefinal
COPY --from=user_setup /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=user_setup /home/homelab /home/homelab
COPY --from=tzdata /homelab/zoneinfo/ /fsroot/usr/share/zoneinfo/
COPY --from=homelab_dir /homelab /homelab
COPY --from=app /var/app /var/app

### Final ###

FROM freikin/dawarich:1.24.0@sha256:5634307e9c9a50abf86112dbda896ea20fc4116c51cf90e391b9c8633b563cf1 AS final
LABEL build.user="matejkosiarcik" \
    dev.dozzle.icon="none"
USER root
RUN --mount=type=bind,from=timezone_cleanup,source=/bin/busybox,target=/tmp/busybox \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
RUN rm -rf '/var/app'
COPY --from=prefinal /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=prefinal --chown=homelab:homelab /home/homelab /home/homelab
COPY --from=prefinal --chown=homelab:homelab /homelab /homelab
COPY --from=prefinal --chown=homelab:homelab /var/app /var/app
COPY --from=prefinal --chown=homelab:homelab /fsroot/usr/share/zoneinfo/ /usr/share/zoneinfo/
ENV APPLICATION_PROTOCOL="http" \
    BACKGROUND_PROCESSING_CONCURRENCY="10" \
    BUNDLE_PATH="/var/app/vendor/bundle/ruby/4.0.0/gems" \
    DATABASE_HOST="postgis" \
    DATABASE_NAME="database" \
    DATABASE_PASSWORD="" \
    DATABASE_USERNAME="postgres" \
    DISABLE_TELEMETRY="true" \
    HOMELAB_CONTAINER_NAME="dawarich" \
    HOMELAB_CONTAINER_VARIANT="default" \
    MIN_MINUTES_SPENT_IN_CITY="60" \
    PATH="/homelab/bin:/usr/bin:/bin:/var/app/vendor/bundle/ruby/4.0.0/bin:${PATH}" \
    PROMETHEUS_EXPORTER_ENABLED="true" \
    PROMETHEUS_EXPORTER_HOST="0.0.0.0" \
    PROMETHEUS_EXPORTER_PORT="9394" \
    RAILS_ENV="development" \
    REDIS_PASSWORD="" \
    REDIS_URL="redis://redis:6379" \
    SELF_HOSTED="true" \
    STORE_GEODATA="true" \
    TIME_ZONE="Europe/Bratislava" \
    TZ="UTC" \
    WEBUI_SECRET_KEY=""
USER homelab
# hadolint ignore=DL3025
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{\"url\":\"http://localhost:3000/api/v1/health\",\"bodyJSON\":\".status == \\\"ok\\\"\"}" ]
ENTRYPOINT [ "/bin/sh", "/homelab/entrypoint.sh" ]
CMD []
