#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/home/homelab/.ollama'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

rm -f '/home/homelab/.ollama/history'

printf '%s\n' 'Starting Ollama' >&2
exec ollama serve
