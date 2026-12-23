# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

### User setup ###

FROM gcr.io/distroless/static-debian13:latest@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS user_setup_base
USER root
WORKDIR /workdir

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS user_setup
USER root
WORKDIR /workdir
COPY --from=user_setup_base /etc/group /etc/passwd /etc/
COPY ./docker-images/.shared/build-utils/create-user.sh /workdir/
ARG GID=1000 \
    UID=1000
RUN sh '/workdir/create-user.sh' && \
    pwconv && \
    passwd --lock homelab

### Empty directory and empty file ###

FROM busybox:1.38.0-musl@sha256:d08c8fa1bd2ff48a2e28bab531d5076edf66eed42730a526557206210ebe529c AS busybox_source
USER root
WORKDIR /workdir
RUN mkdir -p '/output/bin' && \
    cp '/bin/busybox' '/output/bin/busybox' && \
    chmod 0111 '/output/bin/busybox'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS busybox
USER root
WORKDIR /workdir
RUN apk add --no-cache grep file binutils
COPY --from=busybox_source /output/bin/busybox /output/bin/busybox
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN strip --strip-all --remove-section='.comment' --remove-section='.note.gnu.build-id' '/output/bin/busybox' && \
    sh '/workdir/validate-executable.sh' '/output/bin/busybox'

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

FROM rust:1.95-slim@sha256:e14e87345b4d5964ddcc3491d27ee046a0f23820f340c3c1e24da6880141f7c0 AS entrypoint_rust_build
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
COPY ./docker-images/smokeping/app-backend/entrypoint/Cargo.toml ./docker-images/smokeping/app-backend/entrypoint/Cargo.lock /workdir/smokeping/app-backend/entrypoint/
WORKDIR /workdir/smokeping/app-backend/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY ./docker-images/.shared/entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/smokeping/app-backend/entrypoint/main.rs ./docker-images/smokeping/app-backend/entrypoint/utils.rs /workdir/smokeping/app-backend/entrypoint/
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
COPY ./docker-images/smokeping/app-backend/entrypoint/main.go ./docker-images/smokeping/app-backend/entrypoint/go.mod /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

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
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/healthcheck'

FROM --platform=$BUILDPLATFORM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS package_ca_certificates
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_package_ca_certificates_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_package_ca_certificates_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS package_tzdata
USER root
WORKDIR /workdir
RUN apk add --no-cache tzdata && \
    mkdir -p '/output/usr/share/zoneinfo/Etc' '/output/usr/share/zoneinfo/Europe' && \
    cp -L '/usr/share/zoneinfo/UTC' '/usr/share/zoneinfo/GMT' '/usr/share/zoneinfo/CET' '/output/usr/share/zoneinfo/' && \
    cp -L '/usr/share/zoneinfo/Etc/UTC' '/usr/share/zoneinfo/Etc/GMT' '/output/usr/share/zoneinfo/Etc/' && \
    cp -L '/usr/share/zoneinfo/Europe/Bratislava' '/usr/share/zoneinfo/Europe/Prague' '/output/usr/share/zoneinfo/Europe/'

FROM --platform=$BUILDPLATFORM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS smokeping_config
USER root
WORKDIR /workdir
RUN apk add --no-cache sed
COPY ./docker-images/smokeping/config/config.conf /output/etc/smokeping/config
COPY ./docker-images/smokeping/config/config.d/ /output/etc/smokeping/config.d/
ARG HOMELAB_APP_EXTERNAL_URL="http://localhost:8080"
RUN sed --in-place "s~^cgiurl =.*~cgiurl = ${HOMELAB_APP_EXTERNAL_URL}/smokeping/smokeping.cgi~" '/output/etc/smokeping/config.d/General'

### App ###

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS gitman
USER root
WORKDIR /workdir
COPY ./docker-images/.shared/dependencies/gitman/requirements.txt /workdir/
ENV PIP_DISABLE_PIP_VERSION_CHECK="1" \
    PIP_ROOT_USER_ACTION="ignore" \
    PYTHONDONTWRITEBYTECODE="1"
RUN --mount=type=cache,target=/root/.cache/pip,sharing=shared,id=homelab_python_pipcache \
    python3 -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' --target '/output/python-vendor'

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS smokeping_gitman
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_smokeping_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_smokeping_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY ./docker-images/smokeping/gitman.yml /workdir/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch && \
    mkdir --parents '/output' && \
    for project in smokeping rrdtool fping; do \
        repository="/workdir/gitman-repositories/${project}" && \
        if [ "$(git -C "${repository}" rev-parse --is-shallow-repository)" = 'true' ]; then \
            retry --times=3 -- git -C "${repository}" fetch --unshallow --tags origin; \
        fi && \
        tag="$(git -C "${repository}" tag --merged HEAD --list | grep --extended-regexp '^v?[0-9]+\.[0-9]+(\.[0-9]+)?$' | sed 's~^v~~' | sort --version-sort | tail --lines 1)" && \
        test -n "${tag}" && \
        printf '%s\n' "${tag}" >"/output/${project}-version.txt" || exit 1; \
    done

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS rrdtool_build
USER root
WORKDIR /workdir
RUN apk add --no-cache coreutils grep build-base ca-certificates curl glib-dev glib-static pcre2-static perl-dev pkgconf
COPY --from=smokeping_gitman /output/rrdtool-version.txt /workdir/
RUN version="$(cat '/workdir/rrdtool-version.txt')" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output '/workdir/rrdtool.tar.gz' "https://github.com/oetiker/rrdtool-1.x/releases/download/v${version}/rrdtool-${version}.tar.gz" && \
    mkdir -p '/workdir/rrdtool' && \
    tar -xzf '/workdir/rrdtool.tar.gz' --strip-components=1 -C '/workdir/rrdtool' && \
    rm '/workdir/rrdtool.tar.gz'
WORKDIR /workdir/rrdtool
RUN CFLAGS='-Os -ffunction-sections -fdata-sections' LDFLAGS='-Wl,--gc-sections,--build-id=none' './configure' \
        --disable-shared --enable-static --with-pic \
        --disable-rrd_graph --disable-rrd_restore --disable-rrdcached --disable-rrdcgi \
        --disable-libdbi --disable-librados --disable-libwrap \
        --disable-docs --disable-examples --disable-perl --disable-python --disable-ruby --disable-lua --disable-tcl && \
    make -j"$(nproc)" -C src librrd.la
WORKDIR /workdir/rrdtool/bindings/perl-shared
# The upstream Perl binding does not guard optional restore and export functions
RUN perl -0777 -i -pe 's~(\nint\nrrd_restore\(\.\.\.\).*?)(?=\nint\nrrd_flushcached)~\n#ifdef HAVE_RRD_RESTORE\n$1\n#endif\n~s or die "RRDs restore binding not found\n"; s~(\nvoid\nrrd_xport\(\.\.\.\).*?)(?=\nSV\*\nrrd_info)~\n#ifdef HAVE_RRD_GRAPH\n$1\n#endif\n~s or die "RRDs export binding not found\n"' './RRDs.xs' && \
    ABS_TOP_BUILDDIR='/workdir/rrdtool' ABS_TOP_SRCDIR='/workdir/rrdtool' perl Makefile.PL INSTALLDIRS=vendor && \
    make -j"$(nproc)" \
        LDFROM="\$(OBJECT) /workdir/rrdtool/src/.libs/librrd.a -Wl,-Bstatic $(pkg-config --static --libs glib-2.0) -Wl,-Bdynamic -lm" \
        LDDLFLAGS='-shared -Wl,--gc-sections,--build-id=none,--exclude-libs,ALL' && \
    make pure_install DESTDIR='/output' && \
    rm --recursive '/output/usr/share/man' && \
    strip --strip-unneeded --remove-section='.comment' '/output/usr/lib/perl5/vendor_perl/auto/RRDs/RRDs.so' && \
    readelf -d '/output/usr/lib/perl5/vendor_perl/auto/RRDs/RRDs.so' >'/workdir/rrds-dynamic.txt' && \
    if grep --extended-regexp '\(NEEDED\).*(librrd|libglib|libpcre|libxml|libcairo|libpango)|\(TEXTREL\)' '/workdir/rrds-dynamic.txt'; then \
        printf '%s\n' 'Unexpected shared library dependency in backend RRDs' >&2; exit 1; \
    fi && \
    perl -I'/output/usr/lib/perl5/vendor_perl' -I'/output/usr/share/perl5/vendor_perl' -MRRDs -e 'print "$RRDs::VERSION\n"'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS fping_build
USER root
WORKDIR /workdir
RUN apk add --no-cache grep build-base ca-certificates curl file binutils
COPY --from=smokeping_gitman /output/fping-version.txt /workdir/
RUN version="$(cat '/workdir/fping-version.txt')" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output '/workdir/fping.tar.gz' "https://fping.org/dist/fping-${version}.tar.gz" && \
    mkdir -p '/workdir/fping' && \
    tar -xzf '/workdir/fping.tar.gz' --strip-components=1 -C '/workdir/fping' && \
    rm '/workdir/fping.tar.gz'
WORKDIR /workdir/fping
RUN CFLAGS='-Os -flto=auto' LDFLAGS='-static -flto=auto -Wl,-O1,--build-id=none' './configure' && \
    make -j"$(nproc)" && \
    mkdir -p '/output' && \
    cp './src/fping' '/output/fping' && \
    strip --strip-all --remove-section='.comment' '/output/fping' && \
    chmod 0111 '/output/fping'
COPY ./docker-images/.shared/build-utils/validate-executable.sh /workdir/
RUN sh '/workdir/validate-executable.sh' '/output/fping'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS smokeping_build
USER root
WORKDIR /workdir
RUN apk add --no-cache sed ca-certificates curl make perl
COPY --from=rrdtool_build /output/ /
COPY --from=smokeping_gitman /output/smokeping-version.txt /workdir/
RUN version="$(cat '/workdir/smokeping-version.txt')" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output '/workdir/smokeping.tar.gz' "https://oss.oetiker.ch/smokeping/pub/smokeping-${version}.tar.gz" && \
    mkdir -p '/workdir/smokeping' && \
    tar -xzf '/workdir/smokeping.tar.gz' --strip-components=1 -C '/workdir/smokeping' && \
    rm '/workdir/smokeping.tar.gz'
WORKDIR /workdir/smokeping
# Backport modern RRDtool escaping from https://github.com/oetiker/SmokePing/pull/494
# hadolint ignore=SC2016
RUN './configure' --prefix='/usr/share/smokeping' --bindir='/usr/sbin' --sysconfdir='/etc/smokeping' && \
    make -C lib install DESTDIR='/output' && \
    make -C bin install DESTDIR='/output' && \
    mkdir -p '/output/etc/smokeping' '/output/usr/share/smokeping' && \
    cp './etc/basepage.html.dist' '/output/etc/smokeping/basepage.html' && \
    cp './etc/smokemail.dist' '/output/etc/smokeping/smokemail' && \
    cp './LICENSE' './COPYRIGHT' '/output/usr/share/smokeping/' && \
    rm '/output/usr/sbin/smokeinfo' '/output/usr/sbin/smokeping_cgi' '/output/usr/sbin/tSmoke' && \
    sed --in-place 's~$FindBin::RealBin/../etc/config~/etc/smokeping/config~g' '/output/usr/sbin/smokeping' && \
    chmod 0555 '/output/usr/sbin/smokeping' && \
    chmod 0444 '/output/etc/smokeping/basepage.html' '/output/etc/smokeping/smokemail' && \
    sed --in-place 's~if ( $RRDs::VERSION >= 1.199908 ){~{~g' '/output/usr/share/smokeping/lib/Smokeping.pm' '/output/usr/share/smokeping/lib/Smokeping/Graphs.pm'
# Explicit call syntax lets Perl compile unused graph code without a graph binding
RUN sed --in-place 's~RRDs::graph @task~RRDs::graph(@task)~g' '/output/usr/share/smokeping/lib/Smokeping.pm' '/output/usr/share/smokeping/lib/Smokeping/Graphs.pm'

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS runtime
USER root
WORKDIR /workdir
RUN apk add --no-cache coreutils lddtree perl perl-cgi perl-config-grammar perl-digest-hmac perl-libwww
COPY --from=rrdtool_build /output/ /
COPY ./docker-images/smokeping/copy-runtime.sh /workdir/
RUN sh '/workdir/copy-runtime.sh' '/usr/bin/perl'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/cache/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/data/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/logs/healthcheck/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/tmpfs/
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
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=package_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/ssl/certs/
COPY --from=package_ca_certificates --chown=0:0 --chmod=0444 /etc/ssl/certs/ca-certificates.crt /output/etc/ssl/certs/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/smokeping/
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/smokeping/config.d/
COPY --from=smokeping_config --chown=0:0 --chmod=0444 /output/etc/smokeping/config /output/etc/smokeping/
COPY --from=smokeping_config --chown=0:0 --chmod=0444 /output/etc/smokeping/config.d/ /output/etc/smokeping/config.d/
COPY --from=smokeping_build --chown=0:0 /output/ /output/
COPY --from=rrdtool_build --chown=0:0 /output/ /output/
COPY --from=fping_build --chown=0:0 --chmod=0111 /output/fping /output/usr/sbin/
COPY --from=runtime --chown=0:0 /output/ /output/
COPY --from=busybox --chown=0:0 --chmod=0111 /output/bin/busybox /output/bin/sh
COPY --from=empty_dir --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=healthcheck_build --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=empty_dir --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM scratch AS final
USER root
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="smokeping" \
    HOMELAB_CONTAINER_VARIANT="backend" \
    PATH="/usr/sbin:/usr/bin:/bin" \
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
USER homelab
HEALTHCHECK --interval=10s --start-period=30s --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'process:///perl', processArgument: '/usr/sbin/smokeping'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
