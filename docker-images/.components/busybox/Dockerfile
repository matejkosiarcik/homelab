ARG BUSYBOX_BUILD_PLATFORM=$TARGETPLATFORM

# hadolint ignore=DL3029
FROM --platform=$BUSYBOX_BUILD_PLATFORM busybox:1.38.0-musl@sha256:d08c8fa1bd2ff48a2e28bab531d5076edf66eed42730a526557206210ebe529c AS busybox_package
USER root
WORKDIR /workdir
RUN mkdir -p '/output/bin' && \
    cp -a '/bin/busybox' '/output/bin/busybox' && \
    chmod 0111 '/output/bin/busybox'

# hadolint ignore=DL3029
FROM --platform=$BUSYBOX_BUILD_PLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS busybox_validate
USER root
WORKDIR /workdir
RUN apk add --no-cache --no-progress grep file binutils
COPY --from=busybox_package /output/bin/busybox /output/bin/busybox
COPY --from=build_utils /validate-executable.sh /workdir/
RUN strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' '/output/bin/busybox' && \
    sh '/workdir/validate-executable.sh' '/output/bin/busybox'

FROM scratch AS busybox_final
COPY --from=busybox_validate /output/bin/busybox /output/bin/busybox
USER 0
