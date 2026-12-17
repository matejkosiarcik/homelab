#!/bin/sh
set -euf

printf '%s\n' 'Starting PostgreSQL' >&2
exec docker-entrypoint.sh postgres -c config_file='/homelab/postgresql.conf' -c hba_file='/homelab/pg_hba.conf'
