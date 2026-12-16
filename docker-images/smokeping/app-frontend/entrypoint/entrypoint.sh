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
check_volume_directory 'ro' '/homelab/data'
check_volume_directory 'rw' '/homelab/cache'
check_volume_directory 'rw' '/homelab/logs/healthcheck'
check_volume_directory 'rw' '/homelab/tmpfs'

# Prepare runtime directories
mkdir -m 0700 '/homelab/tmpfs/dynamic'

# Wait for backend
log INFO 'Waiting for SmokePing backend'
if ! timeout 30s sh -c '
    until find "/homelab/data" -type f -name "*.rrd" | grep --quiet .; do
        sleep 1
    done
'; then
    log ERROR 'SmokePing backend did not become available within 30 seconds'
    exit 1
fi
log INFO 'SmokePing backend is available'

# Start
log INFO 'Starting Lighttpd'
exec lighttpd -D -f '/etc/lighttpd/lighttpd.conf'
