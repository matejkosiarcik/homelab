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
    # $1 - log level
    # $2+ - message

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
check_volume_directory 'rw' '/homelab/tmpfs'

# Check mounted files for correct mode
check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/ca.pem'
check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/cert.pem'
check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/key.pem'

config='/homelab/sockguard.yaml'

log INFO 'Validating config'
sockguard validate -c "${config}"
log INFO 'Config is valid'

log INFO 'Starting server'
exec sockguard serve -c "${config}" "${@}"
