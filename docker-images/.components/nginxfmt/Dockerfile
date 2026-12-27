FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS nginxfmt_runtime
USER root
WORKDIR /workdir
COPY --from=component_python /runtime/python/ /runtime/python/
ENV PATH="/runtime/python/current/bin:${PATH}" \
    PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"

FROM nginxfmt_runtime AS nginxfmt_package
COPY ./requirements.txt /workdir/
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab__components_nginxfmt_nginxfmt_package_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM nginxfmt_runtime AS nginxfmt_final
COPY --from=nginxfmt_package /output/python-vendor/ /output/python-vendor/
ENV PATH="/output/python-vendor/bin:${PATH}" \
    PYTHONPATH="/output/python-vendor"
USER 0
