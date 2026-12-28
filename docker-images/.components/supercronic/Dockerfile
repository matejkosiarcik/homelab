FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS supercronic_source
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_supercronic_supercronic_source_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_supercronic_supercronic_source_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /runtime/python/ /runtime/python/
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
COPY ./gitman.yml /workdir/
COPY --from=component_gitconfig /output/.gitconfig /root/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:/runtime/python/current/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab__components_supercronic_supercronic_source_gitcache \
    retry --times=3 -- gitman install --quiet && \
    find '.' -type d -name '.git' -prune -exec rm --recursive --force {} \; && \
    mkdir --parents '/output' && \
    mv '/workdir/gitman-repositories' '/output/gitman-repositories'

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS supercronic_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_supercronic_supercronic_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_supercronic_supercronic_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=supercronic_source /output/gitman-repositories/supercronic/ ./supercronic/
WORKDIR /workdir/supercronic
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab__components_supercronic_supercronic_build_gomodcache \
    retry --times=3 --delay=10 -- go mod download
ARG HOMELAB_BUILD_ENV=dev
# Go parses the quotes in GOFLAGS to keep the compiler flags together
# hadolint ignore=SC2090
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab__components_supercronic_supercronic_build_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab__components_supercronic_supercronic_build_gobuildcache \
    case "${HOMELAB_BUILD_ENV}" in \
        dev) export GOFLAGS="'-gcflags=all=-N -l'" ;; \
        prod) export GOFLAGS='' ;; \
        *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;; \
    esac && \
    mkdir --parents '/output' && \
    CGO_ENABLED='0' GOOS='linux' retry --times=3 --delay=10 -- go build -installsuffix cgo -o '/output/supercronic' -ldflags='-s -w -buildid=' -buildvcs=false -trimpath && \
    strip --strip-all --remove-section='.comment' '/output/supercronic' && \
    chmod 0111 '/output/supercronic'
WORKDIR /workdir
COPY --from=build_utils /validate-executable.sh /workdir/
RUN sh './validate-executable.sh' '/output/supercronic'

FROM scratch AS supercronic_final
COPY --from=supercronic_build /output/supercronic /output/supercronic
USER 0
