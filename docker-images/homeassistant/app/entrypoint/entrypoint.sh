#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/config'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Symlink main config files (configuration.yaml)
find '/homelab/config' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/$(basename "${1}")" "/config/$(basename "${1}")"' - {} \;

# Symlink dashboard files
rm -rf '/config/dashboards'
mkdir -p '/config/dashboards'
find '/homelab/config/dashboards' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/dashboards/$(basename "${1}")" "/config/dashboards/$(basename "${1}")"' - {} \;

# Symlink script files
mkdir -p '/config/scripts'
find '/config/scripts' -type l -mindepth 1 -maxdepth 1 -exec sh -c 'case "$(readlink "${1}")" in "/homelab/config/scripts/"*) rm -f "${1}" ;; esac' - {} \;
find '/homelab/config/scripts' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/scripts/$(basename "${1}")" "/config/scripts/$(basename "${1}")"' - {} \;

printf '%s\n' 'Starting Home Assistant' >&2
exec '/init'
