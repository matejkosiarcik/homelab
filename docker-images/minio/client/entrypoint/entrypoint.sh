#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/homelab/logs/healthcheck'

printf 'starting\n' >'/homelab/tmpfs/status.txt'
chmod 0644 '/homelab/tmpfs/status.txt'

sh '/homelab/main.sh'

printf 'started\n' >'/homelab/tmpfs/status.txt'
exec sleep infinity
