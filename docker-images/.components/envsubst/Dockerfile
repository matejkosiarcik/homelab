FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS envsubst_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_envsubst_envsubst_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_envsubst_envsubst_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./go.mod /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab__components_envsubst_envsubst_build_gomodcache \
    retry --times=3 --delay=10 -- go mod download
ARG HOMELAB_BUILD_ENV=dev
# A specific version is used and Go parses the quotes in GOFLAGS to keep the compiler flags together
# hadolint ignore=DL3062,SC2090
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab__components_envsubst_envsubst_build_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab__components_envsubst_envsubst_build_gobuildcache \
    case "${HOMELAB_BUILD_ENV}" in \
        dev) export GOFLAGS="'-gcflags=all=-N -l'" ;; \
        prod) export GOFLAGS='' ;; \
        *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;; \
    esac && \
    envsubst_version="$(awk '/github.com\/a8m\/envsubst/ {print $NF; exit}' '/workdir/go.mod')" && \
    test -n "${envsubst_version}" && \
    CGO_ENABLED='0' GOOS='linux' retry --times=3 --delay=10 -- go install -ldflags='-s -w -buildid=' -installsuffix cgo -buildvcs=false -trimpath "github.com/a8m/envsubst/cmd/envsubst@${envsubst_version}" && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/go/bin/envsubst' && \
    mkdir -p '/output' && \
    mv '/go/bin/envsubst' '/output/envsubst' && \
    chmod 0111 '/output/envsubst'
COPY --from=build_utils /validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/envsubst'

FROM scratch AS envsubst_final
COPY --from=envsubst_build /output/envsubst /output/envsubst
USER 0
