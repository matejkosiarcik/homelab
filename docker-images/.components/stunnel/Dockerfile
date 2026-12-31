FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS stunnel_version
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_stunnel_stunnel_version_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_stunnel_stunnel_version_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /runtime/python/ /runtime/python/
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
COPY ./gitman.yml /workdir/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:/runtime/python/current/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
# Keep the checkout and Git operations in one step so the cache remains available
# hadolint ignore=DL3003
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab__components_stunnel_stunnel_version_gitcache \
    retry --times=3 -- gitman install --quiet --fetch && \
    cd /workdir/gitman-repositories/stunnel && \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow origin; \
    fi && \
    tag="$(git tag --merged HEAD --list 'stunnel-*' | grep --extended-regexp '^stunnel-[0-9]+\.[0-9]+$' | sort --version-sort | tail --lines 1)" && \
    version="$(printf '%s\n' "${tag}" | sed --quiet --regexp-extended 's~^stunnel-([0-9]+\.[0-9]+)$~\1~p')" && \
    test -n "${version}" && \
    mkdir --parents '/output' && \
    printf '%s\n' "${version}" >'/output/stunnel-version.txt'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS stunnel_build
USER root
WORKDIR /workdir
RUN apk add --no-cache grep build-base ca-certificates curl file linux-headers openssl-dev openssl-libs-static zlib-static
COPY --from=stunnel_version /output/stunnel-version.txt /workdir/
RUN version="$(cat '/workdir/stunnel-version.txt')" && \
    archive="stunnel-${version}.tar.gz" && \
    download() { \
        curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
            --output "$1" "https://www.stunnel.org/downloads/$1" || \
        curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
            --output "$1" "https://www.stunnel.org/archive/${version%%.*}.x/$1"; \
    } && \
    download "${archive}" && \
    download "${archive}.sha256" && \
    sha256sum -c "${archive}.sha256" && \
    mkdir -p '/workdir/stunnel' && \
    tar -xzf "${archive}" --strip-components=1 -C '/workdir/stunnel'
WORKDIR /workdir/stunnel
ARG HOMELAB_BUILD_ENV=dev
RUN case "${HOMELAB_BUILD_ENV}" in \
        dev) optimization='-O0' ;; \
        prod) optimization='-O2' ;; \
        *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;; \
    esac && \
    mkdir -p '/output' && \
    CFLAGS="${optimization} -fPIE" PATH=".:${PATH}" configure --prefix='/homelab' --with-ssl='/usr' --disable-shared --disable-systemd --disable-libwrap && \
    make -j"$(getconf _NPROCESSORS_ONLN)" && \
    gcc -static-pie -Wl,--build-id=none,-z,noexecstack -o '/output/stunnel' src/stunnel-*.o -lssl -lcrypto -lz && \
    strip --strip-all --remove-section='.comment' '/output/stunnel' && \
    chmod 0111 '/output/stunnel'
COPY --from=build_utils /validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/stunnel' --pie

FROM scratch AS stunnel_final
COPY --from=stunnel_build /output/stunnel /output/stunnel
USER 0
