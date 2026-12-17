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
check_volume_directory 'rw' '/var/lib/registry'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

log INFO 'Waiting for Redis to be available'
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'; then
    log ERROR 'Redis did not become available'
    exit 1
fi
log INFO 'Redis is available'

registry_config_input_file='/homelab/config.yml'
registry_config_output_file='/homelab/tmpfs/config.yml'

envsubst -no-digit -no-unset -no-empty -i "${registry_config_input_file}" -o "${registry_config_output_file}" || {
    log ERROR "$(printf 'An error happened during processing of %s to %s' "${registry_config_input_file}" "${registry_config_output_file}")"
    exit 1
}

# Start
log INFO 'Starting Docker Registry'
exec registry serve "${registry_config_output_file}"
