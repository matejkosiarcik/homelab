#!/bin/sh
set -eu

target="$(uname -m)-unknown-linux-musl"
cargo build --locked --offline --release --target "${target}"
mkdir -p '/output'
cp "./target/${target}/release/entrypoint" '/output/entrypoint'
strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' '/output/entrypoint'
chmod 0100 '/output/entrypoint'
sh '/workdir/validate-executable.sh' '/output/entrypoint'
