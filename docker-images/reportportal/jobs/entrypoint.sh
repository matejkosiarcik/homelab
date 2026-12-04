#!/bin/sh
set -euf

RP_PROBE_ADDRESS="${RP_DB_URL#jdbc:postgresql://}"
RP_PROBE_ADDRESS="${RP_PROBE_ADDRESS%%\?*}"
export RP_PROBE_ADDRESS

printf '%s\n' 'Waiting for PostgreSQL' >&2
# shellcheck disable=SC2016
if ! busybox timeout 90s busybox sh -c '
    until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
        busybox sleep 1
    done
' sh '{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client.key"}'; then
    printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
    exit 1
fi
printf '%s\n' 'PostgreSQL is available' >&2

exec '/bin/sh' -c 'exec java ${JAVA_OPTS} -jar "${APP_DIR}"/service-jobs-*exec.jar'
