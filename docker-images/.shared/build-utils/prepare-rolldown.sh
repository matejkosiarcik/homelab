#!/bin/sh
set -eu

# Use the WASM binding on older x86_64 CPUs without AVX2
if [ "$(uname -m)" = 'x86_64' ] && ! grep -qw 'avx2' /proc/cpuinfo; then
    rolldown_version="$(node --print 'require("./node_modules/rolldown/package.json").version')"
    tmpdir="$(mktemp -d)"
    trap 'rm -rf "${tmpdir}"' EXIT
    npm install --prefix "${tmpdir}" --no-save --package-lock=false --ignore-scripts --no-audit --no-fund --loglevel=error --force "@rolldown/binding-wasm32-wasi@${rolldown_version}"
    copy_missing() {
        source="$1"
        target="./node_modules/${source#"${tmpdir}/node_modules/"}"
        if [ ! -e "${target}" ]; then
            mkdir -p "$(dirname "${target}")"
            cp -R "${source}" "${target}"
        fi
    }
    for source in "${tmpdir}"/node_modules/*; do
        [ -d "${source}" ] || continue
        case "$(basename "${source}")" in
            @*)
                for scoped in "${source}"/*; do
                    [ -d "${scoped}" ] && copy_missing "${scoped}"
                done
                ;;
            *) copy_missing "${source}" ;;
        esac
    done
fi
