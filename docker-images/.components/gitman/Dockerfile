FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:0f67aa500f18586fe4e9bb124c4431661e28e5254fddab76027fc8b8fc751b8a AS gitman_package
USER root
WORKDIR /workdir
COPY --from=component_python /runtime/python/ /runtime/python/
COPY ./requirements.txt /workdir/
ENV PATH="/runtime/python/current/bin:${PATH}"
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab__components_gitman_gitman_package_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM scratch AS gitman_final
COPY --from=gitman_package /runtime/python/ /runtime/python/
COPY --from=gitman_package /output/python-vendor/ /output/python-vendor/
USER 0
