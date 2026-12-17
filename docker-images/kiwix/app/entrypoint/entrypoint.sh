#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'ro' '/homelab/data'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Start server
printf '%s\n' 'Starting Kiwix' >&2
sh '/homelab/main.sh'

# Setup monitoring and restart server when ZIM files change
inotifywait --monitor --recursive --event attrib,close_write,create,delete,modify,move --format '%w%f' '/homelab/data' | xargs -n1 sh '/homelab/main.sh' &

# Wait forever
exec sleep infinity
