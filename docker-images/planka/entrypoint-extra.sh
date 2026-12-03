# shellcheck disable=SC2148

saved_shell_options="${-}" # Preserve the calling entrypoint's shell options
set -euf

# Define portable datetime format
date_supports_milliseconds="$(date '+%3N')"
case "${date_supports_milliseconds}" in
[0-9][0-9][0-9]) milliseconds_format="%3N" ;;
*) milliseconds_format="000" ;;
esac
datetime_format="+%Y-%m-%dT%H:%M:%S.${milliseconds_format}Z"

log() {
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
check_volume_directory 'rw' '/app/data'
check_volume_directory 'rw' '/app/logs'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

DATABASE_URL="postgresql://postgres:${DATABASE_PASSWORD}@postgres/database"
export DATABASE_URL

# Wait for PostgreSQL before running the upstream entrypoint
log INFO 'Waiting for PostgreSQL'
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
        sleep 1
    done
' sh '{url: "postgres://postgres/database", username: "postgres", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client.key"}'; then
    log ERROR 'PostgreSQL did not become available'
    exit 1
fi
log INFO 'PostgreSQL is available'

# Restore the calling entrypoint's shell options
case "${saved_shell_options}" in *e*) ;; *) set +e ;; esac
case "${saved_shell_options}" in *u*) ;; *) set +u ;; esac
case "${saved_shell_options}" in *f*) ;; *) set +f ;; esac
unset saved_shell_options
