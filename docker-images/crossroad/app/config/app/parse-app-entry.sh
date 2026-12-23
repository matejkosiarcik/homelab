#!/bin/sh
set -euf

app_dir_path="$(realpath "${1}")"
output_filepath="$(realpath "${2}")"

script_dir="$(CDPATH='' cd -- "$(dirname -- "${0}")" && pwd)"
repository_root="$(git -C "${script_dir}" rev-parse --show-toplevel)"

# Prefer GNU sed when it is installed with a separate executable name
if command -v gsed >'/dev/null' 2>&1; then
    sed() {
        command gsed "$@"
    }
fi

# shellcheck source=/dev/null
. "${repository_root}/docker-images/.shared/build-utils/parse-app-entry-utils.sh"

## Get config values for this specific app ##

app_type="$(get_app_type "${app_dir_path}")"
app_full_name_pretty="$(get_app_full_name_pretty "${app_dir_path}")"
app_full_name_machine="$(get_app_full_name_machine "${app_dir_path}")"
app_full_name_env="$(get_app_full_name_env "${app_dir_path}")"
app_domain="$(get_app_domain "${app_dir_path}")"
server_name="$(get_server_name_pretty "${app_dir_path}")"

## Output ##

tmpfile="$(mktemp)"
{
    printf '\n'
    printf '  - app_type: "%s"\n' "${app_type}"
    printf '    domain: "%s"\n' "${app_domain}"
    printf '    full_name_env: "%s"\n' "${app_full_name_env}"
    printf '    full_name_machine: "%s"\n' "${app_full_name_machine}"
    printf '    full_name_pretty: "%s"\n' "${app_full_name_pretty}"
} >>"${tmpfile}"

sed --regexp-extended "s~<<app-name-pretty>>~${app_full_name_pretty}~g;s~<<app-name-machine>>~${app_full_name_machine}~g;s~<<app-env>>~${app_full_name_env}~g;s~<<server>>~${server_name}~g" <"${tmpfile}" >>"${output_filepath}"
rm --force "${tmpfile}"
