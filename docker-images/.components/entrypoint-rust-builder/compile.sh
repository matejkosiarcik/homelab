#!/bin/sh
set -eu

case "${HOMELAB_BUILD_ENV:-dev}" in
    dev)
        export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=256
        export CARGO_PROFILE_RELEASE_LTO=false
        export CARGO_PROFILE_RELEASE_OPT_LEVEL=0
        ;;
    prod)
        export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
        export CARGO_PROFILE_RELEASE_LTO=thin
        export CARGO_PROFILE_RELEASE_OPT_LEVEL=2
        ;;
    *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;;
esac
# NOTE: For absolute optimization, use:
# export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1
# export CARGO_PROFILE_RELEASE_LTO=fat
# export CARGO_PROFILE_RELEASE_OPT_LEVEL=3

target="$(uname -m)-unknown-linux-musl"
cargo build --locked --offline --release --target "${target}"
mkdir -p '/output'
cp "./target/${target}/release/entrypoint" '/output/entrypoint'
strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' '/output/entrypoint'
chmod 0100 '/output/entrypoint'
sh '/workdir/validate-executable.sh' '/output/entrypoint'
