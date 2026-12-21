#!/bin/sh
set -euf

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

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/data'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

log INFO 'Waiting for Docker API through SockGuard'
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "https://docker-sockguard:2375/_ping", body: "OK", tlsServerCACert: "/homelab/tls-certs/client/docker-sockguard/ca.pem", tlsClientCert: "/homelab/tls-certs/client/docker-sockguard/cert.pem", tlsClientKey: "/homelab/tls-certs/client/docker-sockguard/key.pem"}'; then
    log ERROR 'Docker API did not become available through SockGuard'
    exit 1
fi
log INFO 'Docker API is available'

log INFO 'Rendering config'
config_in='/homelab/runwisp.toml'
config_out="${RUNWISP_CONFIG:-}"
if [ -z "${config_out}" ]; then
    log ERROR 'RUNWISP_CONFIG is unset'
    exit 1
fi
envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
    log ERROR "$(printf 'An error happened during processing of %s to %s' "${config_in}" "${config_out}")"
    exit 1
}
chmod 0600 "${config_out}"
log INFO 'RunWisp config rendered successfully'

log INFO 'Validating RunWisp config'
runwisp validate
log INFO 'RunWisp config is valid'

log INFO 'Starting RunWisp daemon'
exec runwisp daemon
