FROM --platform=$BUILDPLATFORM ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f AS python_source

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS python_package
COPY --from=python_source /uv /usr/local/bin/uv
WORKDIR /workdir
COPY ./.python-version /workdir/
RUN --mount=type=cache,target=/root/.cache/uv,sharing=locked,id=homelab__components_python_python_package_uvcache \
    UV_PYTHON_INSTALL_DIR=/workdir/python-installations uv python install --no-bin && \
    python_path="$(UV_PYTHON_INSTALL_DIR=/workdir/python-installations uv python find --managed-python --resolve-links)" && \
    python_version="$(cat .python-version)" && \
    mkdir --parents "/runtime/python/${python_version}" && \
    cp --archive "$(dirname "$(dirname "${python_path}")")/." "/runtime/python/${python_version}/" && \
    ln --symbolic "${python_version}" '/runtime/python/current' && \
    /runtime/python/current/bin/python3 --version

FROM scratch AS python_final
COPY --from=python_package /runtime/python/ /runtime/python/
USER 0
