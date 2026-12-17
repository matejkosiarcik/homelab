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
check_volume_directory 'rw' '/prometheus'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

process_template() {
    input_file="${1}"
    output_file="${2}"

    if [ ! -f "${input_file}" ]; then
        log ERROR "$(printf 'Template file %s not found' "${input_file}")"
        exit 1
    fi

    tmpfile="$(mktemp)"
    variables_in_config="$(sed --quiet --regexp-extended 's~.*\$\{?([A-Za-z_][A-Za-z0-9_]*).*~\1~p' <"${input_file}" | sort -u || true)"

    # This is an extra step to base64 decode some variables (ending in "_ENCRYPTED")
    printf '%s\n' "${variables_in_config}" | while read -r variable; do
        value="$(printenv "${variable}" || true)"

        if printf '%s' "${variable}" | grep --extended-regexp '_ENCRYPTED$' >'/dev/null' 2>&1; then
            value="$(printf '%s' "${value}" | base64 -d 2>'/dev/null')" || {
                log ERROR "$(printf 'Failed to base64 decode variable %s' "${variable}")"
                exit 1
            }
            printf "export %s='%s'\n" "${variable}" "${value}" >>"${tmpfile}"
        fi
    done

    # shellcheck source=/dev/null
    . "${tmpfile}"
    rm -f "${tmpfile}"

    envsubst -no-digit -no-unset -no-empty -i "${input_file}" -o "${output_file}" || {
        log ERROR "$(printf 'An error happened during processing of %s to %s' "${input_file}" "${output_file}")"
        exit 1
    }
}

process_template '/homelab/web.yml' '/homelab/tmpfs/web.yml'
process_template '/homelab/prometheus.yml' '/homelab/tmpfs/prometheus.yml'

promtool check web-config '/homelab/tmpfs/web.yml'
promtool check config '/homelab/tmpfs/prometheus.yml'

log INFO 'Starting Prometheus'
exec prometheus \
    --config.file='/homelab/tmpfs/prometheus.yml' \
    --storage.tsdb.path='/prometheus' \
    --storage.tsdb.retention.time=30d \
    --web.config.file='/homelab/tmpfs/web.yml'
