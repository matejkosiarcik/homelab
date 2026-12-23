# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Dependencies ###

FROM component_entrypoint_rust_builder AS entrypoint_rust_build
COPY ./entrypoint/Cargo.toml ./entrypoint/Cargo.lock /workdir/build/service/entrypoint/
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
COPY ./entrypoint/*.rs /workdir/build/service/entrypoint/
RUN sh '/workdir/compile.sh'

FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS entrypoint_go_build
USER root
WORKDIR /workdir/build/service/entrypoint
RUN apk add --no-cache grep binutils file
COPY --from=shared_utils ./entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./entrypoint/*.go ./entrypoint/go.mod ./entrypoint/go.sum /workdir/build/service/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=/workdir/.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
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
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM reportportal/service-jobs:6.0.0@sha256:0a5c1f83e23305db4d117118d7db3e4f5509842629af6e553d07d92c1e6d25bc AS final
USER root
RUN rm -rf '/usr/share/zoneinfo'
COPY --from=prefinal /output/ /

# RP_ENVIRONMENT_VARIABLE_CLEAN_ATTACHMENT_CRON - Cron expression for the clean attachments job from database
# RP_ENVIRONMENT_VARIABLE_CLEAN_LOG_CRON - Cron expression for the clean logs job
# RP_ENVIRONMENT_VARIABLE_CLEAN_LAUNCH_CRON - Cron expression for the clean launches job
# RP_ENVIRONMENT_VARIABLE_BATCH-SIZE - Number of launches to be processed in one batch
# RP_ENVIRONMENT_VARIABLE_CLEAN_STORAGE_CRON - Cron expression for the clean storage job (binary storage)
# RP_ENVIRONMENT_VARIABLE_STORAGE_PROJECT_CRON - Cron expression for calculating average project attachments storage job
# RP_ENVIRONMENT_VARIABLE_CLEAN_EXPIREDUSER_CRON - Cron expression for the clean expired user job
# RP_ENVIRONMENT_VARIABLE_CLEAN_EXPIREDUSER_RETENTIONPERIOD - Number of days to keep expired users in the database
# RP_ENVIRONMENT_VARIABLE_NOTIFICATION_EXPIREDUSER_CRON - Cron expression for the notification expired user job
# RP_ENVIRONMENT_VARIABLE_CLEAN_EVENTS_RETENTIONPERIOD - Number of days to keep events in the database
# RP_ENVIRONMENT_VARIABLE_CLEAN_EVENTS_CRON - Cron expression for the clean events job
# RP_ENVIRONMENT_VARIABLE_CLEAN_STORAGE_CHUNKSIZE - Number of binaries to be removed from binary storage by storageProjectCron within one job execution
ENV DATASTORE_PATH="/data/storage" \
    DATASTORE_TYPE="filesystem" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="reportportal-jobs" \
    HOMELAB_CONTAINER_VARIANT="default" \
    JAVA_OPTS="-Djava.io.tmpdir=/tmp/exec -Djava.security.egd=file:/dev/./urandom -XX:+UseG1GC -XX:+UseStringDeduplication -XX:G1ReservePercent=20 -XX:InitiatingHeapOccupancyPercent=60 -XX:MaxRAMPercentage=70.0 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath=/tmp" \
    RP_AMQP_ANALYZER-VHOST="app-analyzer" \
    PATH="${PATH}:/usr/bin:/bin" \
    RP_AMQP_APIPASS="" \
    RP_AMQP_APIPORT="15672" \
    RP_AMQP_APIUSER="rabbitmq" \
    RP_AMQP_HOST="rabbitmq" \
    RP_AMQP_MAXLOGCONSUMER="1" \
    RP_AMQP_PASS="" \
    RP_AMQP_PORT="5672" \
    RP_AMQP_USER="rabbitmq" \
    RP_DB_HOST="postgres" \
    RP_DB_NAME="database" \
    RP_DB_PASS="" \
    RP_DB_PORT="5432" \
    RP_DB_URL="jdbc:postgresql://postgres:5432/database?sslmode=verify-full&sslrootcert=/homelab/certs/postgres-server/postgres.crt&sslcert=/homelab/certs/postgres-client/postgres-client.crt&sslkey=/homelab/certs/postgres-client/postgres-client.pk8" \
    RP_DB_USER="postgres" \
    RP_ENVIRONMENT_VARIABLE_BATCH-SIZE="10000" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_ATTACHMENT_CRON="0 0 */24 * * *" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_EVENTS_CRON="0 30 05 * * *" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_EVENTS_RETENTIONPERIOD="365" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_EXPIREDUSER_CRON="0 0 */24 * * *" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_EXPIREDUSER_RETENTIONPERIOD="365" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_LAUNCH_CRON="0 0 */24 * * *" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_LOG_CRON="0 0 */24 * * *" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_STORAGE_CHUNKSIZE="20000" \
    RP_ENVIRONMENT_VARIABLE_CLEAN_STORAGE_CRON="0 0 */24 * * *" \
    RP_ENVIRONMENT_VARIABLE_NOTIFICATION_EXPIREDUSER_CRON="0 0 */24 * * *" \
    RP_ENVIRONMENT_VARIABLE_STORAGE_PROJECT_CRON="0 */5 * * * *" \
    RP_PROCESSING_LOG_MAXBATCHSIZE="2000" \
    RP_PROCESSING_LOG_MAXBATCHTIMEOUT="6000" \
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
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8686/health'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
