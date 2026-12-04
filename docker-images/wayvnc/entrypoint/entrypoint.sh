#!/bin/sh
set -eu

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

wayvnc_config_input_file='/homelab/config.txt'
wayvnc_config_output_file='/homelab/tmpfs/config.txt'

envsubst -no-digit -no-unset -no-empty -i "${wayvnc_config_input_file}" -o "${wayvnc_config_output_file}" || {
    log ERROR "$(printf 'An error happened during processing of %s to %s' "${wayvnc_config_input_file}" "${wayvnc_config_output_file}")"
    exit 1
}

cp '/homelab/rsa_key.pem' '/homelab/tmpfs/rsa_key.pem'
cp '/homelab/rsa_key.pem.pub' '/homelab/tmpfs/rsa_key.pem.pub'

# shellcheck disable=SC2068
exec wayvnc --config "${wayvnc_config_output_file}" ${@}
