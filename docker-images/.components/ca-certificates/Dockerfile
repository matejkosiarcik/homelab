FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS ca_certificates_package
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_ca_certificates_ca_certificates_package_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_ca_certificates_ca_certificates_package_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*

FROM scratch AS ca_certificates_final
COPY --from=ca_certificates_package /etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/ca-certificates.crt
USER 0
