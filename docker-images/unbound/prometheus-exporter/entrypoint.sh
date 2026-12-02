#!/bin/sh
set -euf

# Define portable datetime format
date_supports_milliseconds="$(busybox date '+%3N')"
case "${date_supports_milliseconds}" in
[0-9][0-9][0-9]) milliseconds_format="%3N" ;;
*) milliseconds_format="000" ;;
esac
datetime_format="+%Y-%m-%dT%H:%M:%S.${milliseconds_format}Z"

log() {
    # $1 - log level
    # $2+ - message

    log_level="${1}"
    shift
    log_timestamp="$(busybox date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/homelab/sock'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

log INFO 'Checking Unbound socket availability'
if busybox timeout 30s busybox sh -c '
    set -euf
    until [ -e "/homelab/sock/unbound.sock" ]; do
        busybox sleep 1
    done
'; then
    true
else
    timeout_status="${?}"
    log ERROR 'Timeout error: Unbound socket did not become available'
    exit "${timeout_status}"
fi
log INFO 'Unbound socket is available'

log INFO 'Starting Unbound Prometheus exporter'
exec unbound_exporter -unbound.host unix:///homelab/sock/unbound.sock
