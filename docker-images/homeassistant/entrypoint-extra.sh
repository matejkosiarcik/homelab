#!/bin/sh

saved_shell_options="${-}" # Preserve the calling entrypoint's shell options
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/config'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

# Symlink main config files (configuration.yaml)
find '/homelab/config' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/$(basename "${1}")" "/config/$(basename "${1}")"' - {} \;

# Symlink custom config files (dashboards,scripts,includes,etc)
rm -rf '/config/dashboards'
mkdir -p '/config/dashboards'
find '/homelab/config/dashboards' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/dashboards/$(basename "${1}")" "/config/dashboards/$(basename "${1}")"' - {} \;

# Restore the calling entrypoint's shell options
case "${saved_shell_options}" in *e*) ;; *) set +e ;; esac
case "${saved_shell_options}" in *u*) ;; *) set +u ;; esac
case "${saved_shell_options}" in *f*) ;; *) set +f ;; esac
unset saved_shell_options
