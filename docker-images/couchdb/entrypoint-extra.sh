# shellcheck disable=SC2148

saved_shell_options="${-}" # Preserve the calling entrypoint's shell options
set -euf

# Define portable datetime format
date_supports_milliseconds="$(date +'%3N')"
case "${date_supports_milliseconds}" in
[0-9][0-9][0-9]) milliseconds_format="%3N" ;;
*) milliseconds_format="000" ;;
esac
datetime_format="+%Y-%m-%dT%H:%M:%S.${milliseconds_format}Z"

log() {
    # $1 - log level
    # $2+ - message

    log_level="${1}"
    shift
    log_timestamp="$(date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

# Copy everything from fake to real "local.d"
mkdir -p '/opt/couchdb/etc/local.d'
cp -R '/homelab/original/opt/couchdb/etc/local.d/.' '/opt/couchdb/etc/local.d'

HMAC_KEY_BASE64="$(printf '%s' "${HMAC_KEY}" | base64)"
export HMAC_KEY_BASE64

tmpdir="$(mktemp -d)"
config_file='/opt/couchdb/etc/local.d/jwt.ini'
config_file_tmp="${tmpdir}/jwt.ini"

envsubst -no-digit -no-unset -no-empty -i "${config_file}" -o "${config_file_tmp}" || {
    log ERROR "$(printf 'An error happened during processing of %s to %s' "${config_file}" "${config_file_tmp}")"
    exit 1
}

mv "${config_file_tmp}" "${config_file}"
rm -rf "${tmpdir}"

# Restore the calling entrypoint's shell options
case "${saved_shell_options}" in *e*) ;; *) set +e ;; esac
case "${saved_shell_options}" in *u*) ;; *) set +u ;; esac
case "${saved_shell_options}" in *f*) ;; *) set +f ;; esac
unset saved_shell_options
