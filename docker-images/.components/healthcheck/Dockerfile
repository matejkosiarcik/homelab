ARG HEALTHCHECK_BUILD_PLATFORM=$TARGETPLATFORM
# hadolint ignore=DL3029
FROM --platform=$HEALTHCHECK_BUILD_PLATFORM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS healthcheck_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_healthcheck_healthcheck_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_healthcheck_healthcheck_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./go.mod ./go.sum /workdir/
ENV CC="musl-gcc"
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab__components_healthcheck_healthcheck_build_gomodcache \
    retry --times=3 --delay=10 -- go mod download
COPY ./main.go /workdir/
ARG HOMELAB_BUILD_ENV=dev
# Go parses the quotes in GOFLAGS to keep the compiler flags together
# hadolint ignore=SC2090
RUN --network=none \
    --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab__components_healthcheck_healthcheck_build_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab__components_healthcheck_healthcheck_build_gobuildcache \
    case "${HOMELAB_BUILD_ENV}" in \
        dev) export GOFLAGS="'-gcflags=all=-N -l'" ;; \
        prod) export GOFLAGS='' ;; \
        *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;; \
    esac && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' retry --times=3 --delay=10 -- go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/healthcheck' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/healthcheck' && \
    chmod 0111 '/output/healthcheck'
COPY --from=build_utils /validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/healthcheck'

FROM scratch AS healthcheck_final
COPY --from=healthcheck_build /output/healthcheck /output/healthcheck
USER 0
