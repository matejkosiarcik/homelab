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

# Wait for the authenticated Docker API to become available
log INFO 'Checking Docker API availability'
if ! busybox timeout 90 busybox sh -c '
    until healthcheck --endpoint "{url: '\''https://docker-sockguard:2375/containers/json'\'', tlsServerCACert: '\''/homelab/tls-certs/client/docker-sockguard/ca.pem'\'', tlsClientCert: '\''/homelab/tls-certs/client/docker-sockguard/cert.pem'\'', tlsClientKey: '\''/homelab/tls-certs/client/docker-sockguard/key.pem'\''}"; do
        busybox sleep 1
    done
'; then
    log ERROR 'Docker API did not become available through SockGuard'
    exit 1
fi
log INFO 'Docker API is available'

exec dozzle agent "${@}"
