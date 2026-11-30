# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM golang:1.27.4-trixie@sha256:430985542100b871e108ccc00e8dcc5eef08ca14ee5825e98ebf563d8ffec4ee AS envsubst_build
USER root
WORKDIR /homelab
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_envsubst_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_envsubst_build_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        binutils file >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY ./docker-images/.shared/dependencies/envsubst/go.mod /homelab/
ENV CGO_ENABLED="0"
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    envsubst_version="$(grep "github.com/a8m/envsubst" <'/homelab/go.mod' | cut -d ' ' -f 3)" && \
    go install -ldflags='-s -w -buildid=' -buildvcs=false "github.com/a8m/envsubst/cmd/envsubst@${envsubst_version}" && \
    strip --strip-all '/go/bin/envsubst' && \
    mv '/go/bin/envsubst' '/homelab/envsubst'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /homelab/
RUN sh './validate-executable.sh' '/homelab/envsubst'

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS user_setup
USER root
WORKDIR /homelab
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
ARG GID=1000
ARG UID=1000
COPY ./docker-images/.shared/build-utils/create-user.sh /homelab/
RUN sh '/homelab/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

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
COPY ./docker-images/wayvnc/config.txt ./docker-images/wayvnc/entrypoint.sh /homelab/
COPY ./docker-images/.shared/entrypoint-utils/check-volume.sh /homelab/

FROM scratch AS prefinal
COPY --from=user_setup /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=user_setup /home/homelab /home/homelab
COPY --from=tzdata /homelab/zoneinfo/ /fsroot/usr/share/zoneinfo/
COPY --from=homelab_dir /homelab /homelab
COPY --from=envsubst_build /homelab/envsubst /fsroot/usr/bin/

### Final ###

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS final
LABEL build.user="matejkosiarcik" \
    dev.dozzle.icon="none"
USER root
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_wayvnc_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_wayvnc_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        wayvnc >'/dev/null' && \
    rm -rf /var/lib/apt/lists/* && \
    rm -rf '/usr/share/zoneinfo'
COPY --from=prefinal /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=prefinal --chown=homelab:homelab /home/homelab /home/homelab
COPY --from=prefinal --chown=homelab:homelab /homelab /homelab
COPY --from=prefinal /fsroot/usr/bin/ /usr/bin/
COPY --from=prefinal --chown=homelab:homelab /fsroot/usr/share/zoneinfo/ /usr/share/zoneinfo/
ARG UID=1000
ENV HOMELAB_CONTAINER_NAME="wayvnc" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/homelab/bin:/usr/bin:/bin:${PATH}" \
    TZ="UTC" \
    WAYLAND_DISPLAY="wayland-0" \
    WAYVNC_PASSWORD="" \
    XDG_RUNTIME_DIR="/run/user/${UID}"
WORKDIR /homelab
USER homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "wayvncctl", "output-list" ]
ENTRYPOINT [ "/bin/sh", "/homelab/entrypoint.sh" ]
CMD []
