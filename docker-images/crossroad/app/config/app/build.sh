#!/bin/sh
set -euf

script_dir="$(CDPATH='' cd -- "$(dirname -- "${0}")" && pwd)"
repository_root="$(git -C "${script_dir}" rev-parse --show-toplevel)"
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT HUP INT TERM
output_file="${tmpdir}/apps.yml"

printf 'apps:\n' >"${output_file}"
find "${repository_root}/sites/home/servers" -path '*/docker-apps/*' -mindepth 3 -maxdepth 3 -type d -not -name '.*' -print >"${tmpdir}/app-dirs"
while IFS= read -r app_dir; do
    app_type=''
    if [ -f "${app_dir}/config/config.yml" ]; then
        app_type="$(yq --raw-output '.app.type // empty' "${app_dir}/config/config.yml")"
    fi
    app_type="${app_type:-$(basename "${app_dir}")}"
    case "${app_type}" in
    dockerstats | dockerstats-* | dozzleagent | dozzleagent-* | gatus | gatus-* | kiwix | kiwix-* | \
        nodeexporter | nodeexporter-* | pihole | pihole-* | unbound | unbound-* | uptimekuma | uptimekuma-* | vnc | vnc-*)
        sh "${script_dir}/parse-app-entry.sh" "${app_dir}" "${output_file}"
        ;;
    *) ;;
    esac
done <"${tmpdir}/app-dirs"
yq --in-place --yaml-output '.apps |= sort_by(.app, .short_name, .full_name, .domain)' "${output_file}"
chmod 0644 "${output_file}"
mv "${output_file}" "${script_dir}/apps.yml"
