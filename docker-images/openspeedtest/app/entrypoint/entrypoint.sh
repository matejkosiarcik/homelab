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
log INFO 'Checking container mount points'
check_volume_directory 'rw' '/homelab/logs/healthcheck'
check_volume_directory 'rw' '/etc/nginx/conf.d'

# Copy everything from fake to real directories
log INFO 'Restoring runtime directories'
cp -R '/homelab/original/etc/nginx/conf.d/.' '/etc/nginx/conf.d'

# Call upstream entrypoint
log INFO 'Executing original entrypoint'
log INFO 'Starting OpenSpeedTest'
exec '/bin/sh' '/homelab/app/docker-entrypoint.sh' '/homelab/app/entrypoint.sh'
