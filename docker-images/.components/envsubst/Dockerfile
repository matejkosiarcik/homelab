FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS envsubst_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_envsubst_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_envsubst_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./go.mod /workdir/
ENV CC="musl-gcc" \
    CGO_ENABLED='0' \
    GOOS='linux'
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    retry --times=3 -- go mod download
# hadolint ignore=DL3062 # False positive - a specific version is used
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    envsubst_version="$(awk '/github.com\/a8m\/envsubst/ {print $NF; exit}' '/workdir/go.mod')" && \
    test -n "${envsubst_version}" && \
    go install -ldflags='-s -w -buildid=' -installsuffix cgo -buildvcs=false -trimpath "github.com/a8m/envsubst/cmd/envsubst@${envsubst_version}" && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/go/bin/envsubst' && \
    mkdir -p '/output' && \
    mv '/go/bin/envsubst' '/output/envsubst' && \
    chmod 0111 '/output/envsubst'
COPY --from=build_utils /validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/envsubst'

FROM scratch AS envsubst_final
COPY --from=envsubst_build /output/envsubst /output/envsubst
USER 0
