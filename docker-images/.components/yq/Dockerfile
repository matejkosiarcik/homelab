FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS yq_runtime
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab__components_yq_yq_runtime_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab__components_yq_yq_runtime_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        jq >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_python /runtime/python/ /runtime/python/
ENV PATH="/runtime/python/current/bin:${PATH}" \
    PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"

FROM yq_runtime AS yq_package
COPY ./requirements.txt /workdir/
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab__components_yq_yq_package_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM yq_runtime AS yq_final
COPY --from=yq_package /output/python-vendor/ /output/python-vendor/
ENV PATH="/output/python-vendor/bin:${PATH}" \
    PYTHONPATH="/output/python-vendor"
USER 0
