#!/bin/sh
set -euf

tmpdir="$(mktemp -d)"
trap 'rm --recursive --force "${tmpdir}"' EXIT

backend_files_list="${tmpdir}/backend-files.txt"
frontend_files_list="${tmpdir}/frontend-files.txt"
manifest_files_list="${tmpdir}/manifest-files.txt"

# Print a combined shasum of all files in the given list
files_shasum() {
    while IFS= read -r file; do
        shasum "${file}"
    done <"${1}" | shasum
}

# Apply a sed command to all files in the given list and fail if nothing changed
# Usage: apply_sed <files-list> <description> <sed-arguments...>
apply_sed() {
    files_list="${1}"
    description="${2}"
    shift 2

    shasum_before="$(files_shasum "${files_list}")"
    while IFS= read -r file; do
        sed "$@" <"${file}" | sponge "${file}"
    done <"${files_list}"
    shasum_after="$(files_shasum "${files_list}")"

    if [ "${shasum_before}" = "${shasum_after}" ]; then
        printf 'Sed did not change any files: %s\n' "${description}" >&2
        exit 1
    fi
}

# Strip the public prefix before routing and prefix login redirects and health checks
find './internal' './cmd' -type f -name '*.go' ! -name '*_test.go' >"${backend_files_list}"
apply_sed "${backend_files_list}" 'Backend router prefix stripping' --regexp-extended 's~(app\.router\.Handler\(\))~http.StripPrefix("/tinyauth", \1)~g'
apply_sed "${backend_files_list}" 'Backend redirects prefix' --regexp-extended 's~%s/(login|unauthorized|error)([^[:alnum:]-]|$)~%s/tinyauth/\1\2~g'
apply_sed "${backend_files_list}" 'Backend healthcheck prefix' --regexp-extended 's~"(/api/healthz)"~"/tinyauth\1"~g'

# Prefix frontend routes, navigation, and API requests
find './frontend/src' -type f \( -name '*.ts' -o -name '*.tsx' \) >"${frontend_files_list}"
apply_sed "${frontend_files_list}" 'Frontend paths prefix' --regexp-extended 's~([^[:alnum:]./\\])/(api|login|logout|continue|totp|forgot-password|unauthorized|error|oidc)([^[:alnum:]-]|$)~\1/tinyauth/\2\3~g'
apply_sed "${frontend_files_list}" 'Frontend root routes prefix' --regexp-extended 's~(path|to)="/"~\1="/tinyauth/"~g'
apply_sed "${frontend_files_list}" 'Frontend root navigation prefix' --regexp-extended 's~navigate\("/"\)~navigate("/tinyauth/")~g'

# Prefix icon paths in the web manifest
find './frontend' -type f -name '*.webmanifest' >"${manifest_files_list}"
apply_sed "${manifest_files_list}" 'Web manifest icon paths prefix' 's~"src": "/~"src": "/tinyauth/~g'
