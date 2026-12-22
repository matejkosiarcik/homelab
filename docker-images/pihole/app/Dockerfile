# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS user_setup
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_pihole_user_setup_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_pihole_user_setup_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        moreutils && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    grep --extended-regexp '^homelab:' <'/etc/group' | sed 's~^homelab~pihole~' | sponge --append '/etc/group' && \
    grep --extended-regexp '^homelab:' <'/etc/passwd' | sed 's~^homelab~pihole~' | sponge --append '/etc/passwd' && \
    pwconv && \
    passwd --lock homelab && \
    passwd --lock pihole

### Empty directory and empty file ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_dir
USER root
WORKDIR /workdir
RUN mkdir --parents '/output/empty.d'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS empty_file
USER root
WORKDIR /workdir
RUN mkdir --parents '/output' && \
    touch '/output/empty.txt'

### Dependencies ###

FROM rust:1.100-slim@sha256:bdf548b9314415469f081d13981d641e7720fb716ca288af2006993cdf8fd819 AS entrypoint_rust_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        build-essential cmake file musl-tools perl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    rustup target add "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/.shared/entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/pihole/app/entrypoint/Cargo.toml ./docker-images/pihole/app/entrypoint/Cargo.lock /workdir/pihole/app/entrypoint/
WORKDIR /workdir/pihole/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/pihole/app/entrypoint/main.rs ./docker-images/pihole/app/entrypoint/utils.rs /workdir/pihole/app/entrypoint/
ENV CARGO_PROFILE_RELEASE_CODEGEN_UNITS="1" \
    CARGO_PROFILE_RELEASE_LTO="fat" \
    CARGO_PROFILE_RELEASE_OPT_LEVEL="3" \
    CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc" \
    CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_LINKER="musl-gcc"
RUN target="$(uname -m)-unknown-linux-musl" && \
    CC='musl-gcc' RUSTFLAGS='-C target-feature=+crt-static' cargo build --locked --offline --release --target "${target}" && \
    mkdir -p '/output' && \
    cp "./target/${target}/release/entrypoint" '/output/entrypoint' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS entrypoint_go_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN apk add --no-cache grep binutils file
COPY ./docker-images/.shared/entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/pihole/app/entrypoint/main.go ./docker-images/pihole/app/entrypoint/go.mod ./docker-images/pihole/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS yq
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_yq_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_yq_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        jq python3 python3-pip >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY ./docker-images/.shared/dependencies/yq/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'
ENV PATH="/output/python-vendor/bin:${PATH}" \
    PYTHONPATH="/output/python-vendor"

FROM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS healthcheck_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_healthcheck_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_healthcheck_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        binutils file musl-tools retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
ENV CC="musl-gcc"
COPY ./docker-images/.shared/healthcheck/main.go ./docker-images/.shared/healthcheck/go.mod ./docker-images/.shared/healthcheck/go.sum /workdir/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    retry --times=3 -- go mod download
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/healthcheck' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/healthcheck' && \
    chmod 0111 '/output/healthcheck'
COPY ./docker-images/.shared/build-utils/validate-executable.sh '/workdir/'
RUN sh './validate-executable.sh' '/output/healthcheck'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

### App config ###

FROM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS homelab_repository_current_config
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/build-utils/prepare-monitoring-inputs.py /workdir/
RUN --mount=type=bind,source=./sites/home/servers/,target=/workdir/input/sites/home/servers,readonly \
    --mount=type=bind,source=./docker-compose/,target=/workdir/input/docker-compose,readonly \
    python3 '/workdir/prepare-monitoring-inputs.py' --input '/workdir/input' --output '/output'

FROM yq AS pihole_config_domains
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/build-utils/parse-app-entry-utils.sh ./docker-images/pihole/app/parse-app-entry.sh ./docker-images/pihole/app/extra-domains.txt /workdir/
COPY --from=homelab_repository_current_config /output/sites/home/servers/ /workdir/sites/home/servers/
COPY --from=homelab_repository_current_config /output/docker-compose/ /workdir/docker-compose/
RUN mkdir --parents '/workdir/config' '/workdir/config/FTL' && \
    find '/workdir/sites/home/servers' -path '/workdir/sites/home/servers/*/docker-apps/*' -mindepth 3 -maxdepth 3 -type d -not -name '.*' -print0 | xargs -0 -I% sh '/workdir/parse-app-entry.sh' % '/workdir/app-domains.txt' && \
    cat '/workdir/app-domains.txt' | sed --regexp-extended 's~ *#.*$~~' | grep --extended-regexp --invert-match '^$' | sed --regexp-extended 's~#.*$~~;s~  ~ ~g;s~^ +~~;s~ +$~~' | grep --invert-match --extended-regexp '^ *$' | sort --version-sort >'/workdir/config/custom-domains-apps.txt' && \
    cat '/workdir/extra-domains.txt' | sed --regexp-extended 's~ *#.*$~~' | grep --extended-regexp --invert-match '^$' | sed --regexp-extended 's~#.*$~~;s~  ~ ~g;s~^ +~~;s~ +$~~' | grep --invert-match --extended-regexp '^ *$' | sort --version-sort >'/workdir/config/custom-domains-extra.txt' && \
    cat '/workdir/config/custom-domains-apps.txt' '/workdir/config/custom-domains-extra.txt' | sort --version-sort >'/workdir/config/custom-domains-all.txt' && \
    grep --extended-regexp '^[0-9]' <'/workdir/config/custom-domains-all.txt' >'/workdir/config/custom-domains-type-a.txt' && \
    printf '%s\n' "[ $(sed --regexp-extended 's~^(.*)$~"\1"~' <'/workdir/config/custom-domains-type-a.txt' | tr '\n' ',' | sed --regexp-extended 's~,$~~;s~,~, ~g') ]" >'/workdir/config/FTL/dns.hosts.txt' && \
    grep --extended-regexp '^[a-zA-Z]' <'/workdir/config/custom-domains-all.txt' >'/workdir/config/custom-domains-type-cname.txt' && \
    printf '%s\n' "[ $(sed --regexp-extended 's~^(.*) (.*)$~"\1,\2"~' <'/workdir/config/custom-domains-type-cname.txt' | tr '\n' ',' | sed --regexp-extended 's~,$~~;s~","~", "~g') ]" >'/workdir/config/FTL/dns.cnameRecords.txt' && \
    sed --regexp-extended 's~\.matejhome\.com~~;s~^([0-9]+)\.([0-9]+)\.([0-9]+)\.([0-9]+) ~\4.\3.\2.\1.in-addr.arpa ~' <'/workdir/config/custom-domains-type-a.txt' >'/workdir/config/custom-domains-type-ptr.txt' && \
    printf '%s\n' "[ \"local-ttl=600\", \"ptr-record=1.0.0.127,localhost\", $(sed --regexp-extended 's~^(.*) (.*)$~"ptr-record=\1,\2"~' <'/workdir/config/custom-domains-type-ptr.txt' | tr '\n' ',' | sed --regexp-extended 's~,$~~;s~","~", "~g') ]" >'/workdir/config/FTL/misc.dnsmasq_lines.txt' && \
    mkdir --parents '/output/config/' && \
    cp --archive '/workdir/config/.' '/output/config/'

FROM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS pihole_config_devices
USER root
WORKDIR /workdir
COPY ./docker-images/pihole/app/clients-groups.csv ./docker-images/pihole/app/unfurl-clients-groups.py /workdir/
COPY --from=pihole_config_domains /output/config/custom-domains-apps.txt /workdir/
COPY --from=pihole_config_domains /output/config/custom-domains-all.txt /workdir/config/
RUN mkdir --parents '/output' && \
    python3 '/workdir/unfurl-clients-groups.py' '/workdir/clients-groups.csv' '/workdir/config/custom-domains-all.txt' '/workdir/custom-domains-apps.txt' '/output/clients-groups.txt'

FROM scratch AS pihole_config_final
USER root
WORKDIR /workdir
COPY --from=pihole_config_domains /output/config/ /output/config/
COPY --from=pihole_config_devices /output/clients-groups.txt /output/config/

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /homelab/config/
COPY --from=pihole_config_final --chown=homelab:homelab /output/config/ /homelab/config/
COPY --chown=homelab:homelab --chmod=0555 ./docker-images/pihole/app/setup.sh /homelab/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/sbin/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --chown=0:0 --chmod=0555 ./docker-images/pihole/app/capsh.sh /output/usr/sbin/capsh
COPY --chown=0:0 --chmod=0555 ./docker-images/pihole/app/setcap.sh /output/usr/sbin/setcap
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1755 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM pihole/pihole:2026.12.0@sha256:dfc42061ef48df869b8ac128ff7a5d4af021d113419ac1458995f100f870d026 AS final
USER root
RUN --mount=type=bind,from=prefinal,source=/etc/passwd,target=/etc/passwd,readonly \
    --mount=type=bind,from=prefinal,source=/etc/group,target=/etc/group,readonly \
    rm -rf '/usr/share/zoneinfo' && \
    chown -R homelab:homelab '/macvendor.db' '/etc/.pihole' '/etc/pihole' '/usr/local/bin/pihole' '/usr/bin/pihole-FTL' && \
    mv '/usr/sbin/setcap' '/usr/sbin/setcap-original' && \
    mv '/usr/sbin/capsh' '/usr/sbin/capsh-original' && \
    ln -sf "$(which true)" "$(which crond)"
COPY --from=prefinal /output/ /
ARG GID=1000 \
    UID=1000
ENV DHCP_ACTIVE="false" \
    DNSMASQ_USER="homelab" \
    FTLCONF_dns_blocking_active="true" \
    FTLCONF_dns_blocking_mode="NULL" \
    FTLCONF_dns_blockTTL="600" \
    FTLCONF_dns_domain_local="true" \
    FTLCONF_dns_domain_name="matejhome.com" \
    FTLCONF_dns_domainNeeded="true" \
    FTLCONF_dns_EDNS0ECS="true" \
    FTLCONF_dns_ignoreLocalhost="false" \
    FTLCONF_dns_listeningMode="all" \
    FTLCONF_dns_piholePTR="HOSTNAMEFQDN" \
    FTLCONF_dns_rateLimit_count="0" \
    FTLCONF_dns_rateLimit_interval="0" \
    FTLCONF_dns_replyWhenBusy="BLOCK" \
    FTLCONF_dns_upstreams="1.1.1.1;8.8.8.8;9.9.9.9" \
    FTLCONF_misc_nice="-999" \
    FTLCONF_misc_privacylevel="0" \
    FTLCONF_misc_readOnly="false" \
    FTLCONF_webserver_api_allow_destructive="false" \
    FTLCONF_webserver_api_password="" \
    FTLCONF_webserver_domain="pihole-placeholder" \
    FTLCONF_webserver_interface_theme="default-darker" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="pihole" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin:${PATH}" \
    PIHOLE_GID="${GID}" \
    PIHOLE_UID="${UID}" \
    TZ="UTC"
ARG HOMELAB_APP_FULLNAME="placeholder" \
    HOMELAB_APP_SHORTNAME="placeholder" \
    LABEL_REVISION="unknown"
LABEL dev.dozzle.icon="none" \
    org.opencontainers.image.authors="Matej Kosiarcik" \
    org.opencontainers.image.description="${HOMELAB_APP_FULLNAME}" \
    org.opencontainers.image.documentation="https://github.com/matejkosiarcik/homelab/blob/main/docker-compose/${HOMELAB_APP_SHORTNAME}/README.md" \
    org.opencontainers.image.licenses="MIT" \
    org.opencontainers.image.revision="${LABEL_REVISION}" \
    org.opencontainers.image.source="https://github.com/matejkosiarcik/homelab" \
    org.opencontainers.image.title="${HOMELAB_APP_SHORTNAME}" \
    org.opencontainers.image.vendor="Matej Kosiarcik" \
    org.opencontainers.image.version="1.0.0"
USER homelab:homelab
HEALTHCHECK --interval=10s --start-period=1m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:80/admin'}", "--endpoint", "{url: 'https://localhost:443/admin', insecure: true, noRedirect: true}", "--endpoint", "{url: 'tcpl://:53'}", "--endpoint", "{url: 'udpl://:53'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
