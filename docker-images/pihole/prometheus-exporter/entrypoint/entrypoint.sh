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
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Test app availability before starting
log INFO 'Checking app availability'
# shellcheck disable=SC2016
if busybox timeout 90s busybox sh -c '
    set -euf
    insecure=""
    case "${SKIP_TLS_VERIFICATION-false}" in
    1 | [tT] | [tT][rR][uU][eE]) insecure="--insecure" ;;
    *) true ;;
    esac
    until curl --fail --silent --show-error --max-time 5 --output "/dev/null" ${insecure} "${PIHOLE_PROTOCOL}://${PIHOLE_HOSTNAME}:${PIHOLE_PORT}/api/info/login"; do
        busybox sleep 1
    done
'; then
    true
else
    timeout_status="${?}"
    log ERROR "Timeout error: Pi-hole API did not become available on ${PIHOLE_HOSTNAME}:${PIHOLE_PORT}"
    exit "${timeout_status}"
fi
log INFO 'App check successful'

log INFO 'Starting PiHole Prometheus exporter'
exec pihole-exporter "${@}"
