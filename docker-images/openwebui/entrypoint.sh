#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/homelab/data'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Copy files to real "/app/backend/open_webui/static"
mkdir -p '/app/backend/open_webui/static'
cp -R '/homelab/original/app/backend/open_webui/static/.' '/app/backend/open_webui/static'

exec bash '/app/backend/start.sh' "${@}"
