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
check_volume_directory 'rw' '/var/app/public'
check_volume_directory 'rw' '/var/app/storage'
check_volume_directory 'rw' '/var/app/tmp/imports/watched'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

REDIS_URL="rediss://:${REDIS_PASSWORD}@redis:6379"
export REDIS_URL

# Wait for the database and Redis before starting either application process
log INFO 'Waiting for PostgreSQL and Redis'
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" --endpoint "${2}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "postgres://${DATABASE_HOST}:${DATABASE_PORT}/${DATABASE_NAME}", username: "${DATABASE_USERNAME}", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}' '{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'; then
    log ERROR 'PostgreSQL and Redis did not become available'
    exit 1
fi
log INFO 'PostgreSQL and Redis are available'

if [ "${MODE}" = sidekiq ]; then
    log INFO 'Waiting for Dawarich app'
    # shellcheck disable=SC2016
    if ! timeout 180s sh -c '
        until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
            sleep 1
        done
    ' sh '{url: "http://app-main:3000/api/v1/health", bodyJSON: ".status == \"ok\""}'; then
        log ERROR 'Dawarich app did not become available'
        exit 1
    fi
    log INFO 'Dawarich app is available'
fi

# Copy files to real "/var/app/db"
mkdir -p '/var/app/db'
cp -R '/homelab/original/var/app/db/.' '/var/app/db'

if [ "${MODE}" = app ]; then
    log INFO 'Starting Dawarich web server'
    exec bash './docker/web-entrypoint.sh' './bin/dev' server -p 3000 -b ::
elif [ "${MODE}" = sidekiq ]; then
    log INFO 'Starting Dawarich Sidekiq'
    exec bash './docker/sidekiq-entrypoint.sh' sidekiq
else
    log ERROR "$(printf 'Unknown mode %s' "${MODE}")"
    exit 1
fi
