# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### User setup ###

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS user_setup
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_apache_user_setup_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_apache_user_setup_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        moreutils && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_user_setup /etc/group /etc/passwd /etc/
COPY --from=component_user_setup /output/shadow-original /etc/shadow
RUN grep --extended-regexp '^homelab:' <'/etc/group' | sed 's~^homelab~www-data~' | sponge -a '/etc/group' && \
    grep --extended-regexp '^homelab:' <'/etc/passwd' | sed 's~^homelab~www-data~' | sponge -a '/etc/passwd' && \
    pwconv && \
    passwd --lock homelab && \
    passwd --lock www-data

### Dependencies ###

FROM rust:1.95-slim AS entrypoint_rust_build
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_entrypoint_rust_build_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        build-essential cmake file musl-tools perl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/* && \
    rustup target add "$(uname -m)-unknown-linux-musl"
COPY --from=shared_utils ./entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/apache/app/entrypoint/Cargo.toml ./docker-images/apache/app/entrypoint/Cargo.lock /workdir/apache/app/entrypoint/
WORKDIR /workdir/apache/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY --from=shared_utils ./entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/apache/app/entrypoint/main.rs ./docker-images/apache/app/entrypoint/utils.rs /workdir/apache/app/entrypoint/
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
COPY --from=shared_utils ./build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS entrypoint_go_build
USER root
WORKDIR /workdir/placeholder.d/placeholder.d/entrypoint
RUN apk add --no-cache grep binutils file
COPY --from=shared_utils ./entrypoint-go-utils/ /workdir/.shared/entrypoint-go-utils/
COPY ./docker-images/apache/app/entrypoint/main.go ./docker-images/apache/app/entrypoint/go.mod ./docker-images/apache/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

### App config ###

FROM --platform=$BUILDPLATFORM component_yq AS apache_htaccess_config_1
USER root
WORKDIR /workdir
ARG HOMELAB_APP_TYPE=".template" \
    HOMELAB_ENV=dev
COPY --from=repository_root ./docker-compose/${HOMELAB_APP_TYPE}/config.yml /workdir/
# hadolint ignore=SC2016
RUN yq --arg homelab_env "${HOMELAB_ENV}" 'if .apache.routes == null then . else (.apache.routes) |= map(select(.env == null or .env == $homelab_env) | del(.env)) end' 'config.yml' >'config.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/config.json' '/output/config.json'

FROM --platform=$BUILDPLATFORM component_jinja AS htaccess_config_2
USER root
WORKDIR /workdir
COPY --from=apache_htaccess_config_1 /output/config.json /workdir/
COPY ./docker-images/apache/app/htaccess/.htaccess-extra.j2 /workdir/
RUN jinja2 --strict --filter custom_filters './.htaccess-extra.j2' './config.json' --format json -o './.htaccess-extra' && \
    if grep --quiet --fixed-strings 'ERROR:' './.htaccess-extra' >'/dev/null' 2>&1; then \
        printf 'Apache htaccess is not valid:\n' >&2 && \
        cat './.htaccess-extra' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/.htaccess-extra' '/output/.htaccess-extra'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS htaccess_config_3
USER root
WORKDIR /workdir
COPY --from=htaccess_config_2 /output/.htaccess-extra /workdir/
COPY ./docker-images/apache/app/htaccess/.htaccess /workdir/
RUN sed --expression '/## INSERT_EXTRA_REDIRECTS ##/{' --expression 'r /workdir/.htaccess-extra' --expression 'd'  --expression '}' <'/workdir/.htaccess' >'/workdir/.htaccess-final' && \
    mv '/workdir/.htaccess-final' '/workdir/.htaccess' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/.htaccess' '/output/.htaccess'

FROM --platform=$BUILDPLATFORM component_jinja AS apache_config_2
USER root
WORKDIR /workdir
COPY --from=apache_htaccess_config_1 /output/config.json /workdir/
COPY ./docker-images/apache/app/apache.conf-extra.j2 /workdir/
RUN jinja2 --strict --filter custom_filters './apache.conf-extra.j2' './config.json' --format json -o './apache.conf-extra' && \
    if grep --quiet --fixed-strings 'ERROR:' './apache.conf-extra' >'/dev/null' 2>&1; then \
        printf 'Apache config is not valid:\n' >&2 && \
        cat './apache.conf-extra' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/apache.conf-extra' '/output/apache.conf-extra'

FROM --platform=$BUILDPLATFORM component_yq AS apache_error_documents
USER root
WORKDIR /workdir
COPY --from=repository_root ./docker-images/.components/error-pages/src/_data/errors.yml /workdir/
RUN yq -r '[.[] | select(.enabled != false) | "ErrorDocument " + (.code | tostring) + " /.apache/errors/" + (.code | tostring) + "/index.html"] | .[]' './errors.yml' >'./apache-error-documents.conf' && \
    test -s './apache-error-documents.conf' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/apache-error-documents.conf' '/output/apache-error-documents.conf'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS apache_config_3
USER root
WORKDIR /workdir
COPY --from=apache_config_2 /output/apache.conf-extra /workdir/
COPY --from=apache_error_documents /output/apache-error-documents.conf /workdir/
COPY ./docker-images/apache/app/apache.conf /workdir/
RUN sed --expression '/# <<INSERT_EXTRA_REVERSE_PROXY>>/{' --expression 'r /workdir/apache.conf-extra' --expression 'd' --expression '}' \
        --expression '/# <<INSERT_CUSTOM_ERROR_DOCUMENTS>>/{' --expression 'r /workdir/apache-error-documents.conf' --expression 'd' --expression '}' \
        <'/workdir/apache.conf' >'/workdir/apache.conf-final' && \
    mv '/workdir/apache.conf-final' '/workdir/apache.conf' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/apache.conf' '/output/apache.conf'

### App ###

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/certs/letsencrypt/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/users/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=0444 /output/empty.txt /homelab/users/empty.htpasswd
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/www/
COPY --chown=homelab:homelab ./docker-images/apache/app/www/ /homelab/www/
COPY --from=htaccess_config_3 --chown=homelab:homelab --chmod=0444 /output/.htaccess /homelab/www/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/www/.apache/errors/
COPY --from=component_error_pages --chown=homelab:homelab /output/dist/out/ /homelab/www/.apache/errors/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/apache2/sites-enabled/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/
COPY --from=apache_config_3 --chown=homelab:homelab --chmod=0444 /output/apache.conf /output/etc/apache2/sites-enabled/

### Final ###

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS final
USER root
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_apache_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_apache_final_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        apache2 && \
    rm --recursive --force /var/lib/apt/lists/* && \
    a2enmod auth_basic env headers http2 macro proxy proxy_http proxy_http2 proxy_wstunnel reqtimeout rewrite ssl status && \
    a2dismod -f alias && \
    rm --recursive --force \
        '/etc/apache2/sites-enabled/'* \
        '/etc/apache2/sites-available' \
        '/etc/apache2/conf-available/localized-error-pages.conf' \
        '/etc/apache2/conf-available/other-vhosts-access-log.conf' \
        '/etc/apache2/conf-available/serve-cgi-bin.conf' \
        '/etc/apache2/conf-enabled/localized-error-pages.conf' \
        '/etc/apache2/conf-enabled/other-vhosts-access-log.conf' \
        '/etc/apache2/conf-enabled/serve-cgi-bin.conf' \
        '/etc/apt' \
        '/etc/cron.d' \
        '/etc/cron.daily' \
        '/etc/cron.hourly' \
        '/etc/cron.monthly' \
        '/etc/cron.weekly' \
        '/etc/cron.yearly' \
        '/etc/init.d' \
        '/etc/logrotate.d' \
        '/etc/rc0.d' \
        '/etc/rc1.d' \
        '/etc/rc2.d' \
        '/etc/rc3.d' \
        '/etc/rc4.d' \
        '/etc/rc5.d' \
        '/etc/rc6.d' \
        '/etc/rcS.d' \
        '/etc/systemd' \
        '/etc/ufw' \
        '/usr/lib/apache2/modules/mod_alias.so' \
        '/usr/lib/systemd' \
        '/usr/share/applications' \
        '/usr/share/bash-completion' \
        '/usr/share/bug' \
        '/usr/share/doc' \
        '/usr/share/fish' \
        '/usr/share/info' \
        '/usr/share/lintian' \
        '/usr/share/locale' \
        '/usr/share/man' \
        '/usr/share/menu' \
        '/usr/share/misc' \
        '/usr/share/pixmaps' \
        '/usr/share/polkit-1' \
        '/usr/share/tabset' \
        '/usr/share/terminfo' \
        '/usr/share/apache2/build' \
        '/usr/share/apache2/default-site' \
        '/usr/share/apache2/error' \
        '/usr/share/apache2/icons' \
        '/usr/share/zsh' \
        '/var/cache/apache2' \
        '/var/lib/apache2' \
        '/var/www' && \
    rm --force \
        '/etc/apache2/mods-available/alias.conf' \
        '/etc/apache2/mods-available/alias.load' \
        '/usr/share/apache2/apache2-maintscript-helper' \
        '/usr/bin/ab' \
        '/usr/bin/checkgid' \
        '/usr/bin/fcgistarter' \
        '/usr/bin/htcacheclean' \
        '/usr/bin/htdbm' \
        '/usr/bin/htdigest' \
        '/usr/bin/htpasswd' \
        '/usr/bin/logresolve' \
        '/usr/bin/rotatelogs' \
        '/usr/sbin/a2disconf' \
        '/usr/sbin/a2dismod' \
        '/usr/sbin/a2dissite' \
        '/usr/sbin/a2enconf' \
        '/usr/sbin/a2enmod' \
        '/usr/sbin/a2ensite' \
        '/usr/sbin/a2query' \
        '/usr/sbin/check_forensic' \
        '/usr/sbin/httxt2dbm' \
        '/usr/sbin/split-logfile' && \
    rm --recursive --force '/usr/share/zoneinfo'
COPY --from=prefinal /output/ /
WORKDIR /homelab
# For debugging enable following modules: dump_io log_forensic
# NOTE: "alias" module is disabled because it causes 403/404 errors, see also: https://serverfault.com/questions/153177/apache2-and-icons-path-behaving-differently
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="apache" \
    HOMELAB_CONTAINER_VARIANT="default" \
    PATH="/usr/bin:/bin:${PATH}" \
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
HEALTHCHECK --interval=10s --start-period=2m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:80/.apache', noRedirect: true}", "--endpoint", "{url: 'https://localhost:443/.apache', insecure: true}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
