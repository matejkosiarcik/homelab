FROM --platform=$BUILDPLATFORM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_source

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS user_setup_config
USER root
WORKDIR /workdir
COPY --from=user_setup_source /etc/group /etc/passwd /etc/
COPY ./create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    mkdir -p '/output' && \
    cp -a '/etc/shadow' '/output/shadow-original' && \
    pwconv && \
    passwd --lock homelab
# NOTE: The file "shadow-original" is for when the target Dockerfile needs to add another user, we can't use classic "shadow" after `pwconv`

FROM scratch AS user_setup_final
COPY --from=user_setup_config /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=user_setup_config /output/shadow-original /output/shadow-original
USER 0
