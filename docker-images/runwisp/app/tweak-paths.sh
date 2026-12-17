#!/bin/sh
set -euf

tmpdir="$(mktemp -d)"
trap 'rm --recursive --force "${tmpdir}"' EXIT

text_files_list="${tmpdir}/files.txt"
svelte_files_list="${tmpdir}/svelte-files.txt"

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

# Get a list of valid files to change
find '.' -not -path '*.git/*' -type f -not \( -iname '*.png' -or -iname 'go.mod' -or -iname 'go.sum' -or -iname '*.lock' -or -iname '*.md' \) | while IFS= read -r file; do
    if file "${file}" | grep --quiet 'text' >'/dev/null' 2>&1; then
        printf '%s\n' "${file}" >>"${text_files_list}"
    fi
done

# Change svelte config base-path
if [ ! -f './apps/ui/svelte.config.js' ]; then
    printf 'Svelte config not found at "./apps/ui/svelte.config.js"\n' >&2
    exit 1
fi
printf '%s\n' './apps/ui/svelte.config.js' >"${svelte_files_list}"
apply_sed "${svelte_files_list}" 'Svelte config basepath' 's~base: "",~base: "/runwisp",~'

# Add prefix to paths: "/api", "/health", "/healthz", "/metrics"
apply_sed "${text_files_list}" 'Escaped paths prefix' --regexp-extended 's~([/^])\\/(api|healthz?|metrics)([^[:alnum:]])~\1\\/runwisp\\/\2\3~g'
apply_sed "${text_files_list}" 'Paths prefix' --regexp-extended 's~([^[:alnum:]./\\])/(api|healthz?|metrics)([^[:alnum:]])~\1/runwisp/\2\3~g'
