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

apache_host='apache'
if [ "${HOMELAB_CONTAINER_VARIANT-}" != '' ] && [ "${HOMELAB_CONTAINER_VARIANT}" != 'default' ]; then
    apache_host="${apache_host}-${HOMELAB_CONTAINER_VARIANT}"
fi
APACHE_HOST="${apache_host}"
export APACHE_HOST

# Test apache works and is reachable before starting
log INFO 'Checking Apache status endpoint availability'
if [ "${PROXY_PROMETHEUS_PASSWORD+x}" != 'x' ]; then
    log ERROR 'Could not read PROXY_PROMETHEUS_PASSWORD: environment variable is not set'
    exit 1
fi
# shellcheck disable=SC2016
endpoint='{url: "https://${APACHE_HOST}/.apache/status?auto", basicAuthUsername: "prometheus", basicAuthPassword: "${PROXY_PROMETHEUS_PASSWORD}", insecure: true, noRedirect: true, status: "100-399", timeout: "5s"}'
if [ -z "${PROXY_PROMETHEUS_PASSWORD}" ]; then
    # shellcheck disable=SC2016
    endpoint='{url: "https://prometheus:@${APACHE_HOST}/.apache/status?auto", insecure: true, noRedirect: true, status: "100-399", timeout: "5s"}'
fi
# shellcheck disable=SC2016 # The child shell expands its own positional parameter
if timeout 120s sh -c '
    set -euf
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh "${endpoint}"; then
    true
else
    timeout_status="${?}"
    log ERROR 'Timeout error: Apache status endpoint did not become available'
    exit "${timeout_status}"
fi
log INFO 'Apache status endpoint is available'

# Prepare graceful shutdown
trap 'exit 0' TERM

# Start
log INFO 'Starting Apache Prometheus exporter'
prometheus-apache-exporter --insecure --scrape_uri="https://prometheus:${PROXY_PROMETHEUS_PASSWORD}@${apache_host}/.apache/status?auto" &
program_pid="${!}"
wait "${program_pid}"
