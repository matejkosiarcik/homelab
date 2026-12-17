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

printf 'starting\n' >'/homelab/tmpfs/status.txt'
chmod 0644 '/homelab/tmpfs/status.txt'

# Wait for target container to start
log INFO "Waiting for container ${HOMELAB_SETUP_TARGET_CONTAINER}"
# shellcheck disable=SC2016
if timeout 90s sh -c '
    set -euf
    until [ -n "$(docker ps --quiet --filter name="^${1}\$" --filter status=running)" ]; do
        sleep 1
    done
' sh "${HOMELAB_SETUP_TARGET_CONTAINER}"; then
    true
else
    timeout_status="${?}"
    log ERROR "Timeout error: Container ${HOMELAB_SETUP_TARGET_CONTAINER} did not start"
    exit "${timeout_status}"
fi
log INFO "Container ${HOMELAB_SETUP_TARGET_CONTAINER} found"

sleep "${HOMELAB_SETUP_DELAY-10}"

log INFO "Starting Docker setup in container ${HOMELAB_SETUP_TARGET_CONTAINER}"
if [ -n "${HOMELAB_SETUP_TARGET_USER-}" ]; then
    docker exec --user "${HOMELAB_SETUP_TARGET_USER}" "${HOMELAB_SETUP_TARGET_CONTAINER}" sh '/homelab/setup.sh'
else
    docker exec "${HOMELAB_SETUP_TARGET_CONTAINER}" sh '/homelab/setup.sh'
fi
log INFO "Finished setup in container ${HOMELAB_SETUP_TARGET_CONTAINER}"

printf 'started\n' >'/homelab/tmpfs/status.txt'
exec sleep infinity
