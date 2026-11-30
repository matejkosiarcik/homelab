# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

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

FROM scratch AS prefinal
COPY --from=tzdata /homelab/zoneinfo/ /fsroot/usr/share/zoneinfo/
COPY --from=user_setup /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=user_setup /home/homelab /home/homelab
COPY --from=homelab_dir /homelab /homelab

### Final ###

FROM bitnamilegacy/rabbitmq:4.1.3-debian-12-r1@sha256:9e635efba43143807c003fd52cd741e88ae1b45e4f5739105c8bf8f6f94912fe AS final
LABEL build.user="matejkosiarcik" \
    dev.dozzle.icon="none"
# FROM rabbitmq:4.3.2-management
USER root
RUN --mount=type=bind,from=timezone_cleanup,source=/bin/busybox,target=/tmp/busybox \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
COPY --from=prefinal /etc/group /etc/passwd /etc/shadow /etc/
RUN chown -R 'homelab:homelab' '/opt/bitnami/rabbitmq'
COPY --from=prefinal --chown=homelab:homelab /home/homelab /home/homelab
COPY --from=prefinal --chown=homelab:homelab /homelab /homelab
COPY --from=prefinal --chown=homelab:homelab /fsroot/usr/share/zoneinfo/ /usr/share/zoneinfo/
USER homelab

# RABBITMQ_DISK_FREE_ABSOLUTE_LIMIT - Blocks all procedures when free disk space is less than 50MB, see: https://www.rabbitmq.com/docs/disk-alarms
ENV HOMELAB_CONTAINER_NAME="rabbitmq" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/homelab/bin:/usr/bin:/bin:${PATH}" \
    RABBITMQ_DEFAULT_PASS="" \
    RABBITMQ_DEFAULT_USER="rabbitmq" \
    RABBITMQ_DISK_FREE_ABSOLUTE_LIMIT="100MB" \
    RABBITMQ_MANAGEMENT_ALLOW_WEB_ACCESS="true" \
    RABBITMQ_PLUGINS="rabbitmq_consistent_hash_exchange rabbitmq_management rabbitmq_auth_backend_ldap rabbitmq_shovel rabbitmq_shovel_management" \
    TZ="UTC"

# Port 5672 - AMQP protocol port
# Port 15672 - RabbitMQ dashboard
EXPOSE 5672 15672

HEALTHCHECK --interval=10s --start-period=2m --timeout=10s --retries=3 CMD [ "rabbitmq-diagnostics", "-q", "check_port_listener", "15672" ]
