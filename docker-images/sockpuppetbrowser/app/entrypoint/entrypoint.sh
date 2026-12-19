#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

printf '%s\n' 'Starting Sockpuppet Browser' >&2
exec '/usr/local/bin/entrypoint.sh'
