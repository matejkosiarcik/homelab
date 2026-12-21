#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

RP_PROBE_ADDRESS="${RP_DB_URL#jdbc:postgresql://}"
RP_PROBE_ADDRESS="${RP_PROBE_ADDRESS%%\?*}"
export RP_PROBE_ADDRESS

printf '%s\n' 'Waiting for PostgreSQL' >&2
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}'; then
    printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
    exit 1
fi
printf '%s\n' 'PostgreSQL is available' >&2

printf '%s\n' 'Waiting for RabbitMQ' >&2
# shellcheck disable=SC2016
if ! timeout 180s sh -c '
    until healthcheck --endpoint "${1}" --endpoint "${2}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "tcp://${RP_AMQP_HOST}:${RP_AMQP_PORT}"}' '{url: "http://${RP_AMQP_HOST}:${RP_AMQP_APIPORT}/api/overview", basicAuthUsername: "${RP_AMQP_APIUSER}", basicAuthPassword: "${RP_AMQP_APIPASS}"}'; then
    printf '%s\n' 'RabbitMQ did not become available within 180 seconds' >&2
    exit 1
fi
printf '%s\n' 'RabbitMQ is available' >&2

printf '%s\n' 'Waiting for ReportPortal jobs' >&2
# shellcheck disable=SC2016
if ! timeout 180s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "${RP_JOBS_BASEURL}/health"}'; then
    printf '%s\n' 'ReportPortal jobs did not become available within 180 seconds' >&2
    exit 1
fi
printf '%s\n' 'ReportPortal jobs is available' >&2

printf '%s\n' 'Starting ReportPortal API' >&2
exec sh -c 'java ${JAVA_OPTS} -jar "${APP_DIR}"/service-api-*exec.jar'
