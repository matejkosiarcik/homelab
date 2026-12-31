#!/bin/sh
set -eu

sed -i 's~path = "[^"]*entrypoint-rust-utils"~path = "/workdir/.shared/entrypoint-rust-utils"~' './Cargo.toml'
grep --quiet --fixed-strings 'path = "/workdir/.shared/entrypoint-rust-utils"' './Cargo.toml'
mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src'
touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs'
# Procedural macros run on the build host and can have host-specific dependencies
retry --times=3 -- cargo fetch --locked --target "$(uname -m)-unknown-linux-musl" --target host-tuple
rm '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs'
