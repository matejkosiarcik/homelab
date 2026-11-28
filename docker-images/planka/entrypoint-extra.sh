# shellcheck disable=SC2148

saved_shell_options="${-}" # Preserve the calling entrypoint's shell options
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'rw' '/app/data'
check_volume_directory 'rw' '/app/logs'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

DATABASE_URL="postgresql://postgres:${DATABASE_PASSWORD}@postgres/database"
export DATABASE_URL

# Restore the calling entrypoint's shell options
case "${saved_shell_options}" in *e*) ;; *) set +e ;; esac
case "${saved_shell_options}" in *u*) ;; *) set +u ;; esac
case "${saved_shell_options}" in *f*) ;; *) set +f ;; esac
unset saved_shell_options
