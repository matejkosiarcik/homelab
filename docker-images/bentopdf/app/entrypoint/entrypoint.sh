#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

printf '%s\n' 'Starting BentoPDF Nginx' >&2
exec nginx -e stderr -g 'daemon off;'
