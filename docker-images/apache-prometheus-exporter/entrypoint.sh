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

# Prepare graceful shutdown
trap 'exit 0' TERM

apache_host='apache'
if [ "${HOMELAB_CONTAINER_VARIANT-}" != '' ] && [ "${HOMELAB_CONTAINER_VARIANT}" != 'default' ]; then
    apache_host="${apache_host}-${HOMELAB_CONTAINER_VARIANT}"
fi

# Test apache works and is reachable before starting
APACHE_STATUS_HOST="${apache_host}"
export APACHE_STATUS_HOST
log INFO 'Checking Apache status endpoint availability'
# shellcheck disable=SC2016
if busybox timeout 90s busybox sh -c '
    set -euf
    until curl --fail --silent --show-error --insecure --max-time 5 --user "status:${PROXY_STATUS_PASSWORD}" --output "/dev/null" "https://${APACHE_STATUS_HOST}/.apache/status?auto"; do
        busybox sleep 1
    done
'; then
    true
else
    timeout_status="${?}"
    log ERROR 'Timeout error: Apache status endpoint did not become available'
    exit "${timeout_status}"
fi
log INFO 'Apache status endpoint is available'

# Start
log INFO 'Starting Apache Prometheus exporter'
prometheus-apache-exporter --insecure --scrape_uri="https://status:${PROXY_STATUS_PASSWORD}@${apache_host}/.apache/status?auto" &
program_pid="${!}"
wait "${program_pid}"
