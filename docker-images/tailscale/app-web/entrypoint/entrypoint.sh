#!/bin/sh
set -ef

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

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

log INFO 'Waiting for Tailscale'
# shellcheck disable=SC2016 # The child shell expands its own positional parameter
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh "{url: 'http://app-tailnet:9002/healthz', timeout: '5s'}"; then
    log ERROR 'Tailscale did not become available within 90 seconds'
    exit 1
fi
log INFO 'Tailscale is available'

log INFO 'Waiting for Tailscale socket'
if ! timeout 90s sh -c '
    until [ -e "/homelab/socket/tailscaled.sock" ]; do
        sleep 1
    done
'; then
    log ERROR 'Tailscale socket did not become available within 90 seconds'
    exit 1
fi
log INFO 'Tailscale socket is available'

log INFO 'Starting Tailscale Web UI'
exec tailscale --socket=/homelab/socket/tailscaled.sock web --listen=0.0.0.0:8088 --origin="${HOMELAB_APP_EXTERNAL_URL}"
