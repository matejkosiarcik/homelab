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

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/homelab/logs/healthcheck'
check_volume_directory 'rw' '/homelab/tmpfs'

# Check mounted files for correct mode
check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/ca.pem'
check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/cert.pem'
check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/key.pem'

log INFO 'Filling env placeholders in config'
config_in='/homelab/sockguard.yaml'
config_out='/homelab/tmpfs/sockguard.yaml'
envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
    log ERROR "$(printf 'An error happened during processing of %s to %s' "${config_in}" "${config_out}")"
    exit 1
}

log INFO 'Validating config'
sockguard validate -c "${config_out}"
log INFO 'Config is valid'

log INFO 'Waiting for Docker socket proxy'
# shellcheck disable=SC2016
if busybox timeout 90 busybox sh -c '
    until healthcheck --endpoint "{url: '\''https://docker-socket-proxy:2375/_ping'\'', body: '\''OK'\'', tlsServerCACert: '\''/homelab/tls-certs/client/docker-socket-proxy/ca.pem'\'', tlsClientCert: '\''/homelab/tls-certs/client/docker-socket-proxy/cert.pem'\'', tlsClientKey: '\''/homelab/tls-certs/client/docker-socket-proxy/key.pem'\''}"; do
        busybox sleep 1
    done
'; then
    log INFO 'Docker socket proxy is available'
else
    timeout_status="${?}"
    log ERROR 'Docker socket proxy did not become available'
    exit "${timeout_status}"
fi

log INFO 'Starting server'
exec sockguard serve -c "${config_out}" "${@}"
