#!/bin/sh
set -euf

printf '%s\n' 'Waiting for PostgreSQL' >&2
# shellcheck disable=SC2016
if ! busybox timeout 90s busybox sh -c '
    until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
        busybox sleep 1
    done
' sh '{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'; then
    printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
    exit 1
fi
printf '%s\n' 'PostgreSQL is available' >&2

exec '/code/entrypoint.sh' supervisord -c '/etc/supervisor/conf.d/supervisord.conf'
