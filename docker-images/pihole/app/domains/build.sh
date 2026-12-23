#!/bin/sh
set -euf

script_dir="$(dirname "$(realpath "${0}")")"
git_root_dir="$(git -C "${script_dir}" rev-parse --show-toplevel)"
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT HUP INT TERM

find "${git_root_dir}/sites/home/servers" -path "${git_root_dir}/sites/home/servers/*/docker-apps/*" -mindepth 3 -maxdepth 3 -type d -not -name '.*' -print0 >"${tmpdir}/apps"
xargs -0 -I% sh "${script_dir}/parse-app-entry.sh" % <"${tmpdir}/apps" >"${tmpdir}/domains"
LC_ALL=C sort "${tmpdir}/domains" >"${tmpdir}/app-domains.txt"
mv "${tmpdir}/app-domains.txt" "${script_dir}/app-domains.txt"
chmod 0644 "${script_dir}/app-domains.txt"
