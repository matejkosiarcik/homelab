FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS fs_placeholders_prepare
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d' && \
    touch '/output/empty.txt'

FROM scratch AS fs_placeholders_final
COPY --from=fs_placeholders_prepare /output/ /output/
USER 0
