#!/bin/sh
set -euf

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

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Start the local TLS tunnel used by the exporter
stunnel '/homelab/stunnel.conf' &

# Check the same Docker API route used by the exporter through SockGuard
log INFO 'Checking Docker API availability'
# shellcheck disable=SC2016
if timeout 90s sh -c '
    set -euf
    until curl --fail --silent --show-error --max-time 5 --output "/dev/null" "http://${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}/containers/json"; do
        sleep 1
    done
'; then
    true
else
    timeout_status="${?}"
    log ERROR "Timeout error: Docker API did not become available on ${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}"
    exit "${timeout_status}"
fi
log INFO 'Docker API is available'

log INFO 'Starting Docker Stats exporter'
exec node '/homelab/app/docker_stats_exporter.js' "${@}"
