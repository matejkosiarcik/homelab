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
    # $1 - log level
    # $2+ - message

    log_level="${1}"
    shift
    log_timestamp="$(busybox date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

status_file="$(mktemp)"
trap 'rm -f "${status_file}"' EXIT

stream_status=0
{
    if docker exec --env 'CRON' --user 'homelab' "${1}" sh '/homelab/cron-wrapper.sh'; then
        printf '0\n' >"${status_file}"
    else
        printf '%s\n' "${?}" >"${status_file}"
    fi
} 2>&1 | busybox awk '
    { print; fflush() }
    /\[INFO\]: Job completed successfully$/ { completed = 1 }
    END { if (!completed) exit 1 }
' || stream_status="${?}"

docker_status="$(busybox cat "${status_file}")"
if [ "${docker_status}" -ne 0 ]; then
    log ERROR 'Renovate job returned an error'
    exit "${docker_status}"
fi

if [ "${stream_status}" -ne 0 ]; then
    log ERROR 'Renovate job output ended before successful completion'
    exit 1
fi
