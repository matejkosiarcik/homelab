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

# Wait for the authenticated Docker API to become available
log INFO 'Checking Docker API availability'
if ! timeout 90 sh -c '
    until healthcheck --endpoint "{url: '\''https://docker-sockguard:2375/containers/json'\'', tlsServerCACert: '\''/homelab/tls-certs/client/docker-sockguard/ca.pem'\'', tlsClientCert: '\''/homelab/tls-certs/client/docker-sockguard/cert.pem'\'', tlsClientKey: '\''/homelab/tls-certs/client/docker-sockguard/key.pem'\''}" >"/dev/null" 2>&1; do
        sleep 1
    done
'; then
    log ERROR 'Docker API did not become available through SockGuard'
    exit 1
fi
log INFO 'Docker API is available'

log INFO 'Starting Dozzle Agent'
exec dozzle agent
