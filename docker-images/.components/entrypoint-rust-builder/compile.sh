#!/bin/sh
set -eu

case "${HOMELAB_BUILD_ENV:-dev}" in
dev | prod) ;;
*)
    printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2
    exit 1
    ;;
esac

target="$(uname -m)-unknown-linux-musl"
binary_name="${RUST_BINARY_NAME:-entrypoint}"
RUSTFLAGS="${RUSTFLAGS:-} -L native=$(rustc --print target-libdir --target "${target}")/self-contained"
export RUSTFLAGS

mode="${1:-}"
set -- --locked --offline --release --target "${target}"
if [ "${mode}" = '--dependencies' ]; then
    # Keep compiled dependencies in the image and incremental state in cache mounts
    mkdir -p "${CARGO_TARGET_DIR}/${target}/release"
    ln -s /incremental "${CARGO_TARGET_DIR}/${target}/release/incremental"
    cargo build "$@" --package entrypoint-utils
    exit 0
fi

cargo build "$@"
mkdir -p '/output'
cp "${CARGO_TARGET_DIR}/${target}/release/${binary_name}" "/output/${binary_name}"
strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' "/output/${binary_name}"
chmod 0100 "/output/${binary_name}"
sh '/workdir/validate-executable.sh' "/output/${binary_name}" --pie

printf 'Sccache statistics:\n'
sccache --show-stats
