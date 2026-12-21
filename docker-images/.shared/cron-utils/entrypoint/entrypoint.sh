#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Define portable datetime format
date_supports_milliseconds="$(date '+%3N' 2>&1)"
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

cronfile='/homelab/crontab.cron'

if [ ! -f "${cronfile}" ]; then
    log ERROR "Crontab file ${cronfile} is missing or not a regular file"
    exit 1
fi
if (true >>"${cronfile}") 2>'/dev/null'; then
    log ERROR "Crontab file ${cronfile} must not be writable"
    exit 1
fi

# Run cron indefinitely
printf 'starting\n' >'/homelab/tmpfs/status.txt'
chmod 0644 '/homelab/tmpfs/status.txt'

# Run script initially
if [ "${HOMELAB_CRON_SKIP_INITIAL-}" != '1' ]; then
    log INFO 'Running initial cron job'
    CRON=0 sh '/homelab/cron-wrapper.sh'
fi

# Run cron indefinitely
printf 'started\n' >'/homelab/tmpfs/status.txt'

# Prepare Graceful shutdown
trap 'exit 0' TERM

# Start cron
log INFO "Starting supercronic"
CRON=1 exec supercronic "${cronfile}"
