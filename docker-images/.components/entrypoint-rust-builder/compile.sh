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
cargo build --locked --offline --release --target "${target}"
mkdir -p '/output'
cp "${CARGO_TARGET_DIR}/${target}/release/${binary_name}" "/output/${binary_name}"
strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' "/output/${binary_name}"
chmod 0100 "/output/${binary_name}"
sh '/workdir/validate-executable.sh' "/output/${binary_name}" --pie

printf 'Sccache statistics:\n'
sccache --show-stats
