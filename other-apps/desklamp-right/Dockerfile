# checkov:skip=CKV_DOCKER_8: Must run as root
# TODO: Investigate if it is possible to run as non-root
# checkov:skip=CKV_DOCKER_2: No need for healthcheck

### User setup ###

FROM arduinoci/ci-arduino-cli:v1.6.1@sha256:3d030862939a6b088fda95a4bb5f5305341f191ecd019d9cb3b914128f7e384c AS user_setup
USER root
WORKDIR /workdir
RUN groupadd --system homelab && \
    useradd --system --gid homelab --no-create-home --shell '/usr/sbin/nologin' homelab

### Empty directory and empty file ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir -p '/output/empty.d'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir -p '/output' && \
    touch '/output/empty.txt'

### Dependencies ###

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/homelab/zoneinfo/Etc' '/homelab/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/homelab/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/homelab/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/homelab/zoneinfo/Europe/'

### Prefinal ###

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=package_tzdata --chown=0:0 /homelab/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/homelab/
COPY --chown=homelab:homelab --chmod=0444 ./libraries.txt /output/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/homelab/desklamp-right/
COPY --chown=homelab:homelab --chmod=0444 ./desklamp-right.ino /output/homelab/desklamp-right/

### Final ###

FROM arduinoci/ci-arduino-cli:v1.6.1@sha256:3d030862939a6b088fda95a4bb5f5305341f191ecd019d9cb3b914128f7e384c AS final
ENV PATH="/usr/bin:/bin:${PATH}" \
    TZ="UTC"
LABEL build.user="matejkosiarcik" \
    dev.dozzle.icon="none"
USER root
RUN rm -rf '/usr/share/zoneinfo'
COPY --from=prefinal --chown=0:0 /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=prefinal /output/ /
WORKDIR /homelab
RUN arduino-cli core update-index && \
    arduino-cli core install arduino:mbed_rp2040 && \
    xargs -n1 arduino-cli lib install <'./libraries.txt' && \
    arduino-cli compile -b arduino:mbed_rp2040:pico './desklamp-right' && \
    chown -R homelab:homelab '/homelab'
ENTRYPOINT ["/usr/bin/bash"]
CMD []
