FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS gitconfig_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_gitconfig_gitconfig_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_gitconfig_gitconfig_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    printf '' >'/root/.gitconfig'
# TODO: Re-enable cache below:
# Include the shared anticache file when restoring cache configuration
# RUN printf '' >/root/.gitconfig && \
#     { curl --fail --silent 'https://gitcache-github.matejhome.com' || exit 0; } && \
#     git config --global 'url.https://gitcache-github.matejhome.com/.insteadOf' 'https://github.com/'
RUN mkdir --parents '/output' && \
    cp --archive '/root/.gitconfig' '/output/.gitconfig'

FROM scratch AS gitconfig_final
COPY --from=gitconfig_build /output/.gitconfig /output/.gitconfig
USER 0
