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

printf 'starting\n' >'/homelab/tmpfs/status.txt'
chmod 0644 '/homelab/tmpfs/status.txt'

(
    config_file='/config/config/system.xml'
    # Variables are expanded by the child shell
    # shellcheck disable=SC2016
    if timeout 60s sh -c '
        set -euf
        until [ -f "${1}" ] && [ "$(wc -l <"${1}")" -ne 0 ]; do
            printf "%s [INFO]: %s\n" "$(date -u "${2}")" "Waiting for config file content" >&2
            sleep 1
        done
    ' sh "${config_file}" "${datetime_format}"; then
        log INFO 'Config file found'
    else
        log ERROR 'Timeout error: Jellyfin config did not become available'
        exit 1
    fi

    sleep 5
    temporary_file="$(mktemp '/tmp/jellyfin-config.XXXXXX')"
    trap 'rm -f "${temporary_file}"' EXIT HUP INT TERM
    sed 's~<EnableMetrics>false</EnableMetrics>~<EnableMetrics>true</EnableMetrics>~g' <"${config_file}" >"${temporary_file}"
    if ! grep '<EnableMetrics>true</EnableMetrics>' <"${temporary_file}" >'/dev/null'; then
        log ERROR 'Failed to enable prometheus metrics'
        exit 1
    fi
    cat "${temporary_file}" >"${config_file}"
    log INFO 'Successfully enabled prometheus metrics'
    printf 'started\n' >'/homelab/tmpfs/status.txt'
) &

log INFO 'Starting Jellyfin'
exec '/jellyfin/jellyfin'
