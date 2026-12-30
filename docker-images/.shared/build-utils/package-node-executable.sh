#!/bin/sh
set -eu

if [ "$#" -ne 2 ]; then
    printf 'Usage: %s INPUT_JS OUTPUT_EXECUTABLE\n' "$0" >&2
    exit 1
fi

case "${TARGETARCH:?TARGETARCH must be set}" in
    amd64) arch='x64' ;;
    arm64) arch='arm64' ;;
    *) printf 'Unsupported target architecture: %s\n' "${TARGETARCH}" >&2; exit 1 ;;
esac
node_major="$(node --print 'process.versions.node.split(".")[0]')"
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT

# Fetch and verify the original base before stripping a private copy
node - "${node_major}" "${arch}" "${tmpdir}/node" <<'NODE'
const console = require('node:console');
const { copyFile } = require('node:fs/promises');
const { createRequire } = require('node:module');
const process = require('node:process');
delete process.env.PKG_NODE_PATH;
const pkgRequire = createRequire(require.resolve('@yao-pkg/pkg/package.json'));
const { need } = pkgRequire('@yao-pkg/pkg-fetch');
const [, , major, arch, destination] = process.argv;
need({ nodeRange: `node${major}`, platform: 'linuxstatic', arch })
    .then((source) => copyFile(source, destination))
    .catch((error) => {
        console.error(error);
        process.exitCode = 1;
    });
NODE
strip --strip-all --remove-section='.note.gnu.build-id' --remove-section='.comment' "${tmpdir}/node"
mkdir -p "$(dirname "$2")"
PKG_NODE_PATH="${tmpdir}/node" npx --no-install pkg "$1" \
    --targets "node${node_major}-linuxstatic-${arch}" \
    --no-bytecode --public-packages '*' --public \
    --output "$2"

chmod 0500 "$2"
sh "$(dirname "$0")/validate-executable.sh" "$2" --pie
