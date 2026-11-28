# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### Healthcheck ###

FROM golang:1.27.4-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS healthcheck_build
USER root
WORKDIR /homelab
COPY ./docker-images/.shared/healthchecks/http-healthcheck/main.go ./docker-images/.shared/healthchecks/http-healthcheck/go.mod ./docker-images/.shared/healthchecks/http-healthcheck/go.sum /homelab/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    CGO_ENABLED=0 GOOS=linux go build -installsuffix cgo -o './healthcheck' .

### Dependencies ###

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS yq
USER root
WORKDIR /homelab
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_yq_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_yq_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        jq python3 python3-pip >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY ./docker-images/.shared/dependencies/yq/requirements.txt /homelab/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target './python-vendor'
ENV PATH="/homelab/python-vendor/bin:${PATH}" \
    PYTHONPATH="/homelab/python-vendor"

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS jinja
USER root
WORKDIR /homelab
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_jinja_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_jinja_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        jq python3 python3-pip >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY ./docker-images/.shared/dependencies/jinja/requirements.txt /homelab/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target './python-vendor'
ENV PATH="/homelab/python-vendor/bin:${PATH}" \
    PYTHONPATH="/homelab/python-vendor"

### App config ###

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS config_1
USER root
WORKDIR /homelab
ARG HOMELAB_APP_EXTERNAL_DOMAIN=placeholder.example.com
ARG HOMELAB_APP_EXTERNAL_IP=127.0.0.1
ARG HOMELAB_APP_EXTERNAL_URL=https://placeholder.example.com
ARG HOMELAB_APP_FULLNAME=placeholder
ARG HOMELAB_APP_SHORTNAME=placeholder
ARG HOMELAB_APP_TYPE=placeholder
ARG HOMELAB_ENV=dev
RUN printf 'env:\n' >>'./config-data.yml' && \
    printf '  HOMELAB_APP_EXTERNAL_DOMAIN: %s\n' "${HOMELAB_APP_EXTERNAL_DOMAIN}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_EXTERNAL_IP: %s\n' "${HOMELAB_APP_EXTERNAL_IP}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_EXTERNAL_URL: %s\n' "${HOMELAB_APP_EXTERNAL_URL}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_FULLNAME: %s\n' "${HOMELAB_APP_FULLNAME}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_SHORTNAME: %s\n' "${HOMELAB_APP_SHORTNAME}" >>'./config-data.yml' && \
    printf '  HOMELAB_APP_TYPE: %s\n' "${HOMELAB_APP_TYPE}" >>'./config-data.yml' && \
    printf '  HOMELAB_ENV: %s\n' "${HOMELAB_ENV}" >>'./config-data.yml'

FROM yq AS config_2
USER root
WORKDIR /homelab
COPY --from=config_1 /homelab/config-data.yml /homelab/
RUN yq . './config-data.yml' >'./config-data.json'

FROM jinja AS config_3
USER root
WORKDIR /homelab
COPY --from=config_2 /homelab/config-data.json /homelab/
ARG CONFIG=default
COPY ./docker-images/unbound/app/${CONFIG}.conf.j2 /homelab/unbound.conf.j2
RUN jinja2 --strict './unbound.conf.j2' './config-data.json' --format json -o './unbound.conf' && \
    if grep --quiet --fixed-strings 'ERROR:' './unbound.conf' >'/dev/null' 2>&1; then \
        printf 'Unbound config is not valid:\n' >&2 && \
        cat './unbound.conf' >&2 && \
        exit 1; \
    fi

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS config_4
USER root
WORKDIR /homelab
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_unbound_config_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_unbound_config_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        moreutils >'/dev/null' && \
    rm -rf /var/lib/apt/lists/*
COPY --from=config_3 /homelab/unbound.conf /homelab/
RUN cat -s './unbound.conf' | sponge './unbound.conf'

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS user_setup
USER root
WORKDIR /homelab
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
ARG GID=1000
ARG UID=1000
COPY ./docker-images/.shared/build-utils/create-user.sh /homelab/
RUN sh '/homelab/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### Prefinal ###

FROM scratch AS homelab_dir
WORKDIR /homelab
COPY ./docker-images/unbound/app/entrypoint.sh /homelab/
COPY ./docker-images/.shared/entrypoint-utils/check-volume.sh /homelab/
COPY --from=healthcheck_build /homelab/healthcheck /homelab/bin/
COPY --from=config_4 /homelab/unbound.conf /homelab/

FROM scratch AS prefinal
COPY --from=user_setup /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=user_setup /home/homelab /home/homelab
COPY --from=homelab_dir /homelab /homelab

### Final ###

FROM debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS final
LABEL build.user="matejkosiarcik" \
    dev.dozzle.icon="none"
USER root
ARG CONFIG=default
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_unbound_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_unbound_final_aptlibcache \
    apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
        dnsutils unbound >/dev/null && \
    if [ "${CONFIG}" != 'blackhole' ]; then true && \
        DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install -qq --yes --no-install-recommends --no-install-suggests \
            libcap2-bin >/dev/null && \
        setcap 'cap_net_bind_service=+ep' "$(which unbound)" && \
        DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get purge -qq --yes libcap2-bin >/dev/null && \
    true; fi && \
    rm -rf /var/lib/apt/lists/* && \
    rm -rf \
        /etc/apparmor.d/usr.sbin.unbound \
        /etc/apt \
        /etc/cron.d \
        /etc/cron.daily \
        /etc/cron.hourly \
        /etc/cron.monthly \
        /etc/cron.weekly \
        /etc/cron.yearly \
        /etc/default/unbound \
        /etc/init.d \
        /etc/insserv.conf.d \
        /etc/logrotate.d \
        /etc/rc0.d \
        /etc/rc1.d \
        /etc/rc2.d \
        /etc/rc3.d \
        /etc/rc4.d \
        /etc/rc5.d \
        /etc/rc6.d \
        /etc/rcS.d \
        /etc/resolvconf \
        /etc/systemd \
        /etc/unbound/* \
        /etc/ufw \
        /usr/lib/resolvconf \
        /usr/lib/systemd \
        /usr/lib/tmpfiles.d/unbound.conf \
        /usr/libexec/unbound-helper \
        /usr/share/applications \
        /usr/share/bash-completion \
        /usr/share/bug \
        /usr/share/doc \
        /usr/share/fish \
        /usr/share/info \
        /usr/share/lintian \
        /usr/share/locale \
        /usr/share/man \
        /usr/share/menu \
        /usr/share/misc \
        /usr/share/munin \
        /usr/share/pixmaps \
        /usr/share/polkit-1 \
        /usr/share/tabset \
        /usr/share/terminfo \
        /usr/share/zsh && \
    rm -f \
        /usr/bin/delv \
        /usr/bin/dnstap-read \
        /usr/bin/host \
        /usr/bin/mdig \
        /usr/bin/nslookup \
        /usr/bin/nsupdate \
        /usr/sbin/capsh \
        /usr/sbin/getcap \
        /usr/sbin/getpcaps \
        /usr/sbin/setcap \
        /usr/sbin/unbound-anchor \
        /usr/sbin/unbound-control-setup \
        /usr/sbin/unbound-host
COPY --from=prefinal /etc/group /etc/passwd /etc/shadow /etc/
COPY --from=prefinal --chown=homelab:homelab /home/homelab /home/homelab
COPY --from=prefinal --chown=homelab:homelab /homelab /homelab
WORKDIR /homelab
ENV HOMELAB_CONTAINER_NAME="unbound" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/homelab/bin:${PATH}" \
    TZ="Europe/Bratislava"
USER homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "/bin/sh", "-c", "unbound-control -q -c /homelab/unbound.conf status && exec healthcheck --endpoint '{\"url\":\"tcp://${HOMELAB_APP_EXTERNAL_IP}:53\"}' --endpoint '{\"url\":\"udpl://:53\"}'" ]
ENTRYPOINT [ "/bin/sh", "/homelab/entrypoint.sh" ]
