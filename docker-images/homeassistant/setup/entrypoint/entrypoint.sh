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
    # $1 - log level
    # $2+ - message

    log_level="${1}"
    shift
    log_timestamp="$(date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

log INFO 'Waiting for the Home Assistant app'
# shellcheck disable=SC2016
if ! timeout 60s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 2
    done
' sh "{url: 'http://app:8123', noRedirect: true, status: '200,302'}"; then
    log ERROR 'Home Assistant app did not become available within 60 seconds'
    exit 1
fi
log INFO 'Home Assistant app is ready'

log INFO 'Starting Home Assistant setup'
exec '/nodejs/bin/node' '/homelab/dist/main.js'
