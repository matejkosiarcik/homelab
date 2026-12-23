FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS gitman_package
USER root
WORKDIR /workdir
COPY --from=component_python /runtime/python/ /runtime/python/
ENV PATH="/runtime/python/current/bin:${PATH}"
COPY ./requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM scratch AS gitman_final
COPY --from=gitman_package /runtime/python/ /runtime/python/
COPY --from=gitman_package /output/python-vendor/ /output/python-vendor/
USER 0
