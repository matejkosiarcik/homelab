#!/bin/sh
set -euf

config_file='/homelab/data/config/system.xml'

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

# Wait for config file to be created (mostly relevant for initial setup)
# shellcheck disable=SC2016
if timeout 60s sh -c '
    set -euf
    until [ -f "${1}" ]; do
        printf "%s [INFO]: %s\n" "$(date -u "${2}")" "Waiting for config file" >&2
        sleep 1
    done
    until [ "$(wc -l <"${1}")" -ne 0 ]; do
        printf "%s [INFO]: %s\n" "$(date -u "${2}")" "Waiting for config file content" >&2
        sleep 1
    done
' sh "${config_file}" "${datetime_format}"; then
    true
else
    timeout_status="${?}"
    log ERROR 'Timeout error: Jellyfin config did not become available'
    exit "${timeout_status}"
fi
log INFO 'Config file found'

sleep "${HOMELAB_SETUP_DELAY-5}"

# Enable Prometheus metrics
sed 's~<EnableMetrics>false</EnableMetrics>~<EnableMetrics>true</EnableMetrics>~' <"${config_file}" | sponge "${config_file}"
if ! grep '<EnableMetrics>true</EnableMetrics>' <"${config_file}" >'/dev/null'; then
    log ERROR 'Failed to enable prometheus metrics'
    exit 1
else
    log INFO 'Successfully enabled prometheus metrics'
fi
