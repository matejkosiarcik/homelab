FROM --platform=$BUILDPLATFORM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS npmconfig_package
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_npmconfig_npmconfig_package_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_npmconfig_npmconfig_package_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./npmrc /root/.npmrc
# TODO: Re-enable cache below:
# Include the shared anticache file when restoring cache configuration
# RUN { curl --fail --silent https://npmcache.matejhome.com || exit 0; } && \
#     npm config set proxy https://npmcache.matejhome.com && \
#     npm config set https-proxy https://npmcache.matejhome.com
RUN mkdir --parents '/output' && \
    cp --archive '/root/.npmrc' '/output/.npmrc'

FROM scratch AS npmconfig_final
COPY --from=npmconfig_package /output/.npmrc /output/.npmrc
USER 0
