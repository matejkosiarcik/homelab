# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### App ###

FROM reportportal/migrations:6.0.0@sha256:d21404ffefac0260fff86ededcf8fd81c73e4262b89ffd9c8964c3a82e76ba2a AS entrypoint
USER nonroot
WORKDIR /homelab
COPY ./docker-images/reportportal/migrations/entrypoint-extra-end.sh ./docker-images/reportportal/migrations/entrypoint-extra-start.sh /homelab/
RUN head -n 1 '/entrypoint.sh' >'/homelab/entrypoint-upstream-shebang.sh' && \
    tail -n +2 '/entrypoint.sh' >'/homelab/entrypoint-upstream-rest.sh' && \
    cat '/homelab/entrypoint-upstream-shebang.sh' '/homelab/entrypoint-extra-start.sh' '/homelab/entrypoint-upstream-rest.sh' '/homelab/entrypoint-extra-end.sh' | sed 's~exec /wait-for-it.sh~bash /wait-for-it.sh~g' >'/homelab/entrypoint-final.sh' && \
    chmod u=rx,go= '/homelab/entrypoint-final.sh'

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
USER root
WORKDIR /homelab
COPY --from=healthcheck_build /homelab/healthcheck /homelab/bin/

FROM scratch AS prefinal
COPY --from=user_setup /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=user_setup /home/homelab /home/homelab
COPY --from=tzdata /homelab/zoneinfo/ /fsroot/usr/share/zoneinfo/
COPY --from=homelab_dir /homelab /homelab
COPY --from=entrypoint /homelab/entrypoint-final.sh /fsroot/entrypoint/entrypoint.sh

### Final ###

FROM reportportal/migrations:6.0.0@sha256:d21404ffefac0260fff86ededcf8fd81c73e4262b89ffd9c8964c3a82e76ba2a AS final
LABEL build.user="matejkosiarcik" \
    dev.dozzle.icon="none"
USER root
RUN --mount=type=bind,from=timezone_cleanup,source=/bin/busybox,target=/tmp/busybox \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
COPY --from=prefinal /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=prefinal --chown=homelab:homelab /home/homelab /home/homelab
COPY --from=prefinal --chown=homelab:homelab /homelab /homelab
COPY --from=prefinal --chown=homelab:homelab /fsroot/entrypoint/entrypoint.sh /
COPY --from=prefinal --chown=homelab:homelab /fsroot/usr/share/zoneinfo/ /usr/share/zoneinfo/
USER homelab

ENV HOMELAB_CONTAINER_NAME="reportportal-migrations" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/homelab/bin:/usr/bin:/bin:${PATH}" \
    POSTGRES_DB="database" \
    POSTGRES_PASSWORD="" \
    POSTGRES_PORT="5432" \
    POSTGRES_SERVER="postgres" \
    POSTGRES_SSLMODE="require" \
    POSTGRES_USER="postgres" \
    TZ="UTC"

HEALTHCHECK --interval=10s --start-period=10m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{\"url\":\"file:///homelab/tmpfs/status.txt\",\"body\":\"started\\n\"}" ]
