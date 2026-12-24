FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS entrypoint_go_builder_final
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --chmod=0444 ./fetch-dependencies.sh ./compile.sh /workdir/
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
COPY --from=shared_utils ./entrypoint-go-utils/go.mod ./entrypoint-go-utils/go.sum /workdir/.shared/entrypoint-go-utils/
ENV CC="musl-gcc" \
    CGO_ENABLED='0' \
    GOOS='linux'
ARG HOMELAB_BUILD_ENV=dev
ENV HOMELAB_BUILD_ENV="${HOMELAB_BUILD_ENV}"
WORKDIR /workdir/build/service/entrypoint
