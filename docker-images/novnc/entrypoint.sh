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

# Wait for the VNC backend to accept connections before starting the proxy
log INFO 'Checking VNC backend availability'
# shellcheck disable=SC2016
if timeout 30s sh -c '
    set -euf
    until healthcheck --endpoint "{\"url\":\"tcp://${VNC_SERVER}\"}"; do
        sleep 1
    done
'; then
    true
else
    timeout_status="${?}"
    log ERROR "Timeout error: VNC backend did not become available: ${VNC_SERVER}"
    exit "${timeout_status}"
fi
log INFO 'VNC backend is available'

log INFO 'Starting noVNC proxy'
exec '/usr/share/novnc/utils/novnc_proxy' --listen '0.0.0.0:6080' --vnc "${VNC_SERVER}" --file-only --web-auth --auth-plugin 'BasicHTTPAuth' --auth-source "${WEB_AUTH_USERNAME}:${WEB_AUTH_PASSWORD}"
