# checkov:skip=CKV_DOCKER_8: Must run as root
# TODO: Investigate if it is possible to run as non-root
# checkov:skip=CKV_DOCKER_2: No need for healthcheck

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

FROM scratch AS prefinal
COPY --from=tzdata /homelab/zoneinfo/ /fsroot/usr/share/zoneinfo/

### Final ###

FROM arduinoci/ci-arduino-cli:v1.6.0@sha256:d4fdf0bc45ae10499084aaeb825e51db847bd068246a28b60a00a35a4c092593 AS final
ENV PATH="/homelab/bin:/usr/bin:/bin:${PATH}" \
    TZ="UTC"
LABEL build.user="matejkosiarcik" \
    dev.dozzle.icon="none"
USER root
RUN --mount=type=bind,from=timezone_cleanup,source=/bin/busybox,target=/tmp/busybox \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
RUN groupadd --system homelab && \
    useradd --system --gid homelab --no-create-home --shell /usr/sbin/nologin homelab
COPY --from=prefinal --chown=homelab:homelab /fsroot/usr/share/zoneinfo/ /usr/share/zoneinfo/
WORKDIR /homelab
RUN arduino-cli core update-index && \
    arduino-cli core install arduino:mbed_rp2040
COPY ./libraries.txt /homelab/
RUN xargs -n1 arduino-cli lib install <'./libraries.txt'
COPY ./desklamp-right.ino /homelab/desklamp-right/
RUN arduino-cli compile -b arduino:mbed_rp2040:pico './desklamp-right'
ENTRYPOINT ["bash"]
CMD []
