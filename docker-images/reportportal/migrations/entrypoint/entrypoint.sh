#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Define portable datetime format
date_supports_milliseconds="$(date '+%3N')"
case "${date_supports_milliseconds}" in
[0-9][0-9][0-9]) milliseconds_format="%3N" ;;
*) milliseconds_format="000" ;;
esac
datetime_format="+%Y-%m-%dT%H:%M:%S.${milliseconds_format}Z"

log() {
    log_level="${1}"
    shift
    log_timestamp="$(date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

printf 'starting\n' >'/homelab/tmpfs/status.txt'
chmod 0644 '/homelab/tmpfs/status.txt'

printf '%s\n' 'Waiting for PostgreSQL' >&2
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'; then
    printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
    exit 1
fi
printf '%s\n' 'PostgreSQL is available' >&2

log INFO 'Starting ReportPortal migrations'
'/entrypoint.sh' up

log INFO 'Finished migrations'
printf 'started\n' >'/homelab/tmpfs/status.txt'

exec sleep infinity
