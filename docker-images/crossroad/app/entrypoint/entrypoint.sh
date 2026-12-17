#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/homelab/logs/default/logs'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Copy files to real "/app/.next/server/pages"
mkdir -p '/app/.next/server/pages'
cp -R '/homelab/original/app/.next/server/pages/.' '/app/.next/server/pages'

# Copy files to real "/app/config"
mkdir -p '/app/config'
cp -R '/homelab/config/.' '/app/config'

printf '%s\n' 'Starting Crossroad' >&2
exec '/usr/local/bin/docker-entrypoint.sh' node 'server.js'
