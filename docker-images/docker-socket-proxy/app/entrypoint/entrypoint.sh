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
check_volume_file 'ro' '/homelab/tls-certs/server/server.crt'
check_volume_file 'ro' '/homelab/tls-certs/server/server.key'
check_volume_file 'ro' '/homelab/tls-certs/server/client-ca.crt'

STUNNEL_TIMEOUT_CLOSE="${STUNNEL_TIMEOUT_CLOSE:-900}"
export STUNNEL_TIMEOUT_CLOSE
case "${STUNNEL_TIMEOUT_CLOSE}" in
*[!0-9]*)
    log ERROR 'STUNNEL_TIMEOUT_CLOSE must be a number of seconds'
    exit 1
    ;;
*)
    true
    ;;
esac
config_in='/homelab/stunnel.conf'
config_out='/homelab/tmpfs/stunnel.conf'
envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
    log ERROR "$(printf 'An error happened during processing of %s to %s' "${config_in}" "${config_out}")"
    exit 1
}

haproxy_pid=''
stunnel_pid=''

stop_children() {
    trap - TERM INT

    for child_pid in "${haproxy_pid}" "${stunnel_pid}"; do
        if [ -n "${child_pid}" ]; then
            kill -TERM "${child_pid}" 2>'/dev/null' || true
        fi
    done

    for child_pid in "${haproxy_pid}" "${stunnel_pid}"; do
        if [ -n "${child_pid}" ]; then
            wait "${child_pid}" 2>'/dev/null' || true
        fi
    done
}

log INFO 'Starting HAProxy'
'/docker-entrypoint.sh' &
haproxy_pid="${!}"

# Check Docker through HAProxy before exposing the TLS listener
log INFO 'Waiting for the Docker API'
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "http://127.0.0.1:2376/_ping", body: "OK"}'; then
    log ERROR 'Docker API did not become available'
    stop_children
    exit 1
fi
log INFO 'Docker API is available'

trap 'stop_children; exit 0' TERM INT

log INFO 'Starting stunnel'
stunnel "${config_out}" &
stunnel_pid="${!}"

wait "${haproxy_pid}" "${stunnel_pid}"
