FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS curl_version
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_curl_curl_version_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_curl_curl_version_aptlibcache \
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
# Keep the checkout and Git operations in one step so the cache remains available
# hadolint ignore=DL3003
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab__components_curl_curl_version_gitcache \
    retry --times=3 -- gitman install --quiet --fetch && \
    cd /workdir/gitman-repositories/static-curl && \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow origin; \
    fi && \
    tag="$(git tag --merged HEAD --list | grep --extended-regexp '^[0-9]+\.[0-9]+\.[0-9]+$' | sort --version-sort | tail --lines 1)" && \
    version="${tag}" && \
    test -n "${version}" && \
    mkdir --parents '/output' && \
    printf '%s\n' "${version}" >'/output/curl-tag.txt'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS curl_download
USER root
WORKDIR /workdir
ARG TARGETARCH
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_curl_curl_download_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_curl_curl_download_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl xz-utils >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=curl_version /output/curl-tag.txt /workdir/
RUN tag="$(cat '/workdir/curl-tag.txt')" && \
    case "${TARGETARCH}" in \
        amd64) arch='x86_64' ;; \
        arm64) arch='aarch64' ;; \
        *) printf 'Unsupported target architecture: %s\n' "${TARGETARCH}" >&2; exit 1 ;; \
    esac && \
    asset="curl-linux-${arch}-glibc-${tag}.tar.xz" && \
    tmpdir="$(mktemp --directory)" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${tmpdir}/release.html" \
        "https://github.com/stunnel/static-curl/releases/expanded_assets/${tag}" && \
    expected_sha256="$(grep --fixed-strings "aria-label=\"Copy to clipboard digest for ${asset}\"" "${tmpdir}/release.html" | sed --quiet --regexp-extended 's~.*value="sha256:([0-9a-f]{64})".*~\1~p')" && \
    test "${#expected_sha256}" -eq 64 && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${tmpdir}/curl.tar.xz" \
        "https://github.com/stunnel/static-curl/releases/download/${tag}/${asset}" && \
    printf '%s  %s\n' "${expected_sha256}" "${tmpdir}/curl.tar.xz" >"${tmpdir}/curl.tar.xz.sha256" && \
    sha256sum --check --status "${tmpdir}/curl.tar.xz.sha256" && \
    mkdir --parents "${tmpdir}/curl.d" && \
    tar --extract --xz --file "${tmpdir}/curl.tar.xz" --directory "${tmpdir}/curl.d" && \
    mkdir --parents '/output' && \
    mv "${tmpdir}/curl.d/curl" '/output/curl' && \
    chmod 0111 '/output/curl' && \
    rm --recursive --force "${tmpdir}"

FROM scratch AS curl_final
COPY --from=curl_download /output/curl /output/curl
USER 0
