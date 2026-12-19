#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

printf '%s\n' 'Starting PostgreSQL' >&2
exec docker-entrypoint.sh postgres -c config_file='/homelab/postgresql.conf' -c hba_file='/homelab/pg_hba.conf'
