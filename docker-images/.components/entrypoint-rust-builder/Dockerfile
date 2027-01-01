FROM rust:1.101-slim@sha256:80ef3a39857119e38e07dec5b547e64e0834a0454a94786fd3b4addf82d18f97 AS entrypoint_rust_builder_final
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_entrypoint_rust_builder_entrypoint_rust_builder_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_entrypoint_rust_builder_entrypoint_rust_builder_final_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        build-essential cmake file musl-tools perl retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    rustup target add "$(uname -m)-unknown-linux-musl"
ENV CARGO_TARGET_DIR=/target
RUN --mount=type=cache,target=/target,sharing=locked,id=homelab__components_entrypoint_rust_builder_entrypoint_rust_builder_final_cargotargetcache \
    cargo install sccache mold --locked && \
    ln -s mold "${CARGO_HOME}/bin/ld.mold"
COPY --chmod=0444 ./fetch-dependencies.sh ./compile.sh /workdir/
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
COPY --from=shared_utils ./entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
ENV CARGO_INCREMENTAL=1 \
    CARGO_PROFILE_DEV_CODEGEN_UNITS=8 \
    CARGO_PROFILE_DEV_LTO=off \
    CARGO_PROFILE_DEV_OPT_LEVEL=0 \
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS=8 \
    CARGO_PROFILE_RELEASE_LTO=off \
    CARGO_PROFILE_RELEASE_OPT_LEVEL=0 \
    CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc" \
    CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc" \
    CC='musl-gcc' \
    RUSTFLAGS='-C target-feature=+crt-static -C relocation-model=pic -C link-self-contained=no -C link-arg=-fuse-ld=mold -C link-arg=-static-pie -C link-arg=-Wl,--no-dynamic-linker'
# TODO: Re-enable sccache:
# RUSTC_WRAPPER=sccache
# SCCACHE_CACHE_SIZE=10G
# SCCACHE_DIR=/sccache
WORKDIR /workdir/build/service/entrypoint
COPY --from=shared_utils ./entrypoint-rust-project/Cargo.toml ./entrypoint-rust-project/Cargo.lock ./
RUN sh '/workdir/fetch-dependencies.sh'
COPY --from=shared_utils ./entrypoint-rust-utils/src/*.rs /workdir/.shared/entrypoint-rust-utils/src/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/src/*.rs /workdir/.shared/entrypoint-rust-utils/macros/src/
RUN --mount=type=cache,target=/incremental,sharing=locked,id=homelab__components_entrypoint_rust_builder_entrypoint_rust_builder_final_incrementalcache \
    sh '/workdir/compile.sh' --dependencies
ARG HOMELAB_BUILD_ENV=dev
ENV HOMELAB_BUILD_ENV="${HOMELAB_BUILD_ENV}"
