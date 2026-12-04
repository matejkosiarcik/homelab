# checkov:skip=CKV_DOCKER_8: Must run as root
# TODO: Investigate if it is possible to run as non-root
# checkov:skip=CKV_DOCKER_2: No need for healthcheck

### User setup ###

FROM arduinoci/ci-arduino-cli:v1.6.0@sha256:d4fdf0bc45ae10499084aaeb825e51db847bd068246a28b60a00a35a4c092593 AS user_setup
USER root
WORKDIR /workdir
RUN groupadd --system homelab && \
    useradd --system --gid homelab --no-create-home --shell /usr/sbin/nologin homelab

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

### Dependencies ###

FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS package_tzdata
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

FROM arduinoci/ci-arduino-cli:v1.6.0@sha256:d4fdf0bc45ae10499084aaeb825e51db847bd068246a28b60a00a35a4c092593 AS final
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
    chown -R homelab:homelab /homelab
ENTRYPOINT ["/usr/bin/bash"]
CMD []
