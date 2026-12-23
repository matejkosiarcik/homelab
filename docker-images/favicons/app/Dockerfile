# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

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
COPY --from=shared_utils ./entrypoint-rust-utils/Cargo.toml /workdir/.shared/entrypoint-rust-utils/
COPY --from=shared_utils ./entrypoint-rust-utils/macros/Cargo.toml /workdir/.shared/entrypoint-rust-utils/macros/
COPY ./docker-images/favicons/app/entrypoint/Cargo.toml ./docker-images/favicons/app/entrypoint/Cargo.lock /workdir/favicons/app/entrypoint/
WORKDIR /workdir/favicons/app/entrypoint
RUN mkdir -p '/workdir/.shared/entrypoint-rust-utils/src' '/workdir/.shared/entrypoint-rust-utils/macros/src' && \
    touch '/workdir/.shared/entrypoint-rust-utils/src/lib.rs' '/workdir/.shared/entrypoint-rust-utils/macros/src/lib.rs' && \
    cargo fetch --locked --target "$(uname -m)-unknown-linux-musl"
COPY --from=shared_utils ./entrypoint-rust-utils/ /workdir/.shared/entrypoint-rust-utils/
COPY ./docker-images/favicons/app/entrypoint/main.rs ./docker-images/favicons/app/entrypoint/utils.rs /workdir/favicons/app/entrypoint/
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
COPY ./docker-images/favicons/app/entrypoint/main.go ./docker-images/favicons/app/entrypoint/go.mod ./docker-images/favicons/app/entrypoint/go.sum /workdir/placeholder.d/placeholder.d/entrypoint/
RUN --mount=type=cache,target=/go/pkg/mod,sharing=shared,id=homelab_go_gomodcache \
    --mount=type=cache,target=/root/.cache/go-build,sharing=shared,id=homelab_go_gobuildcache \
    go mod edit -replace=homelab/entrypointutils=../../../.shared/entrypoint-go-utils && \
    mkdir -p '/output' && \
    CGO_ENABLED='0' GOOS='linux' go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.' && \
    strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint' && \
    chmod 0100 '/output/entrypoint'
COPY --from=shared_utils ./build-utils/validate-executable.sh '/workdir/'
RUN sh '/workdir/validate-executable.sh' '/output/entrypoint'

FROM --platform=$BUILDPLATFORM python:3.15.3-slim@sha256:614f36057c9e5cc2d5e0f537d9e6986170e27bc010d05aefe969ab3e11da9f5f AS imagemagick_appimage_version
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_favicons_imagemagick_appimage_gitman_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_favicons_imagemagick_appimage_gitman_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        git retry >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=component_gitman /output/python-vendor/ /workdir/python-vendor/
ENV GITMAN_CACHE="/root/.gitcache" \
    PATH="/workdir/python-vendor/bin:${PATH}" \
    PYTHONPATH="/workdir/python-vendor"
COPY --from=shared_utils ./dependencies/imagemagick-appimage/gitman.yml /workdir/
COPY --from=component_gitconfig /output/.gitconfig /root/
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    retry --times=3 -- gitman install --quiet --fetch
WORKDIR /workdir/gitman-repositories/imagemagick-appimage
RUN --mount=type=cache,target=/root/.gitcache,sharing=locked,id=homelab_gitman_gitcache \
    if [ "$(git rev-parse --is-shallow-repository)" = 'true' ]; then \
        retry --times=3 -- git fetch --unshallow origin; \
    fi && \
    tag="$(git tag --merged HEAD --list | grep --extended-regexp '^[0-9]+(\.[0-9]+)+-[0-9]+@' | sort --version-sort | tail --lines 1)" && \
    version="$(printf '%s\n' "${tag}" | sed --quiet --regexp-extended 's~^([0-9]+(\.[0-9]+)+-[0-9]+)@.*$~\1~p')" && \
    test -n "${version}" && \
    mkdir --parents '/output' && \
    printf '%s\n' "${tag}" >'/output/imagemagick-tag.txt' && \
    printf '%s\n' "${version}" >'/output/imagemagick-version.txt'

FROM debian:13.8-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS imagemagick_final
USER root
WORKDIR /workdir
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=homelab_favicons_imagemagick_final_aptcache \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=homelab_favicons_imagemagick_final_aptlibcache \
    apt-get update --quiet=2 && \
    DEBIAN_FRONTEND=noninteractive DEBCONF_TERSE=yes DEBCONF_NOWARNINGS=yes apt-get install --quiet=2 --yes --no-install-recommends --no-install-suggests \
        ca-certificates curl >'/dev/null' && \
    rm --recursive --force /var/lib/apt/lists/*
COPY --from=imagemagick_appimage_version /output/imagemagick-tag.txt /output/imagemagick-version.txt /workdir/
RUN tag="$(cat '/workdir/imagemagick-tag.txt')" && \
    version="$(cat '/workdir/imagemagick-version.txt')" && \
    encoded_tag="$(printf '%s\n' "${tag}" | sed 's~@~%40~g')" && \
    asset="ImageMagick-${version}-anylinux-$(uname --machine).AppImage" && \
    tmpdir="$(mktemp --directory)" && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${tmpdir}/release.html" \
        "https://github.com/pkgforge-dev/ImageMagick-AppImage/releases/expanded_assets/${encoded_tag}" && \
    expected_sha256="$(grep --fixed-strings "aria-label=\"Copy to clipboard digest for ${asset}\"" "${tmpdir}/release.html" | sed --quiet --regexp-extended 's~.*value="sha256:([0-9a-f]{64})".*~\1~p')" && \
    test "${#expected_sha256}" -eq 64 && \
    curl --fail --silent --show-error --location --retry 5 --retry-connrefused --retry-max-time 60 \
        --output "${tmpdir}/ImageMagick.AppImage" \
        "https://github.com/pkgforge-dev/ImageMagick-AppImage/releases/download/${encoded_tag}/${asset}" && \
    printf '%s  %s\n' "${expected_sha256}" "${tmpdir}/ImageMagick.AppImage" >"${tmpdir}/ImageMagick.AppImage.sha256" && \
    sha256sum --check --status "${tmpdir}/ImageMagick.AppImage.sha256" && \
    chmod a+x "${tmpdir}/ImageMagick.AppImage" && \
    "${tmpdir}/ImageMagick.AppImage" --appimage-extract && \
    mv "./AppDir" '/workdir/imagemagick' && \
    rm --recursive --force "${tmpdir}" && \
    find '/workdir/imagemagick' -mindepth 1 -maxdepth 1 -not -type d -exec rm --force {} \; && \
    find '/workdir/imagemagick' -mindepth 1 -maxdepth 1 -type d -not \( -name 'bin' -or -name 'lib' -or -name 'shared' \) -exec rm --recursive --force {} \; && \
    find '/workdir/imagemagick/shared' -mindepth 1 -maxdepth 1 -not \( -name 'bin' -or -name 'lib' \) -exec rm --force {} \; && \
    find '/workdir/imagemagick/bin' -mindepth 1 -maxdepth 1 -not \( -name 'magick' -or -name 'convert' \) -exec rm --force {} \; && \
    find '/workdir/imagemagick/shared/bin' -mindepth 1 -maxdepth 1 -not \( -name 'magick' -or -name 'convert' \) -exec rm --force {} \; && \
    find '/workdir/imagemagick/lib' -mindepth 1 -maxdepth 1 -type d -not \( -name 'ImageMagick-*' -or -name 'sharun-preload' \) -exec rm --recursive --force {} \; && \
    find '/workdir/imagemagick/lib' -path '*/ImageMagick-*/modules-*/coders/*' -not \( -name 'icon.*' -or -name 'png.*' -or -name 'webp.*' \) -exec rm --force {} \; && \
    find '/workdir/imagemagick/lib' -path '*/ImageMagick-*/modules-*/*' -name 'filters' -prune -exec rm --recursive --force {} \; && \
    find '/workdir/imagemagick/lib' -mindepth 1 -maxdepth 1 \( -type f -or -type l \) \
        -not \( \
            -name 'ld-linux-*' -or \
            -name 'libanl.so*' -or \
            -name 'libbrotlicommon.so*' -or \
            -name 'libbrotlidec.so*' -or \
            -name 'libbz*.so*' -or \
            -name 'libc.so*' -or \
            -name 'libcrypt.so*' -or \
            -name 'libdl.so*' -or \
            -name 'libexpat.so*' -or \
            -name 'libfftw*.so*' -or \
            -name 'libfontconfig.so*' -or \
            -name 'libfreetype.so*' -or \
            -name 'libfribidi.so*' -or \
            -name 'libgcc_s.so*' -or \
            -name 'libglib-*.*.so*' -or \
            -name 'libgomp.so*' -or \
            -name 'libgraphite*.so*' -or \
            -name 'libharfbuzz.so*' -or \
            -name 'liblcms*.so*' -or \
            -name 'liblqr-*.so*' -or \
            -name 'libltdl.so*' -or \
            -name 'libm.so*' -or \
            -name 'libMagickCore-*.*.so*' -or \
            -name 'libMagickWand-*.*.so*' -or \
            -name 'libpcre*-*.so*' -or \
            -name 'libpng*.so*' -or \
            -name 'libpthread.so*' -or \
            -name 'libraqm.so*' -or \
            -name 'libresolv.so*' -or \
            -name 'librt.so*' -or \
            -name 'libsharpyuv.so*' -or \
            -name 'libutil.so*' -or \
            -name 'libwebp.so*' -or \
            -name 'libwebpdemux.so*' -or \
            -name 'libwebpmux.so*' -or \
            -name 'libX11.so*' -or \
            -name 'libXau.so*' -or \
            -name 'libxcb.so*' -or \
            -name 'libXdmcp.so*' -or \
            -name 'libXext.so*' -or \
            -name 'libxml*.so*' -or \
            -name 'libz.so*' \
        \) -exec rm --recursive --force {} \; && \
    coders_dir="$(find '/workdir/imagemagick/lib' -type d -path '*/ImageMagick-*/modules-*/coders' -print -quit | sed --regexp-extended 's~^/workdir/imagemagick/lib~~')" && \
    printf '%s\n' '+' '+/sharun-preload' "+${coders_dir}" >'/workdir/imagemagick/lib/lib.path'
COPY ./docker-images/favicons/app/test-icons/test.png ./docker-images/favicons/app/test-icons/test.ico /workdir/test-icons/
ENV PATH="/workdir/imagemagick/bin:${PATH}"
RUN tmpdir="$(mktemp --directory)" && \
    mkdir --parents "${tmpdir}/ico2png" "${tmpdir}/png2png" && \
    magick convert -background none -auto-orient '/workdir/test-icons/test.ico' "${tmpdir}/ico2png/test.png" && \
    magick convert -background none -resize 100x100 -auto-orient '/workdir/test-icons/test.png' "${tmpdir}/png2png/test.png" && \
    rm --recursive --force "${tmpdir}" && \
    chmod 0111 '/workdir/imagemagick/bin/magick' '/workdir/imagemagick/bin/convert' && \
    mkdir --parents '/output' && \
    mv '/workdir/imagemagick' '/output/imagemagick'

### App config ###

FROM --platform=$BUILDPLATFORM component_yq AS urls_config_1
USER root
WORKDIR /workdir
ARG HOMELAB_APP_TYPE=".template" \
    HOMELAB_ENV="dev"
COPY --from=repository_root ./docker-compose/${HOMELAB_APP_TYPE}/config.yml /workdir/
# hadolint ignore=SC2016
RUN yq --arg app_type "${HOMELAB_APP_TYPE}" --arg homelab_env "${HOMELAB_ENV}" '\
        def default_object: if . == null or . == "" or . == "undefined" then {} else . end; \
        (.apache.routes | default_object) as $urls | \
        (.favicons | default_object) as $favicons | \
        if (($favicons.default // "") | . != "" and (test("^(@[^/]+|/.*|https?://[^/]+/.*)$") | not)) then \
            error("favicons.default must be @<icon>, /<path> or http(s)://<host>/<path>") \
        else . end | \
        {app_type: $app_type, favicons: $favicons, \
            proxy_urls: (if ($urls | type) == "array" then \
                $urls | map(select(.env == null or .env == $homelab_env) | del(.env)) \
            else $urls end)} \
    ' '/workdir/config.yml' >'/workdir/app.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/app.json' '/output/app.json'

FROM --platform=$BUILDPLATFORM component_jinja AS urls_config_2
USER root
WORKDIR /workdir
COPY --from=urls_config_1 /output/app.json /workdir/
COPY ./docker-images/favicons/app/urls.yml.j2 /workdir/
RUN jinja2 --strict --filter custom_filters './urls.yml.j2' './app.json' --format json -o './urls.yml' && \
    if grep --quiet --fixed-strings 'ERROR:' './urls.yml' >'/dev/null' 2>&1; then \
        printf 'URLs config is not valid:\n' >&2 && \
        cat './urls.yml' >&2 && \
        exit 1; \
    fi && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/urls.yml' '/output/urls.yml'

FROM --platform=$BUILDPLATFORM component_yq AS urls_config_3
USER root
WORKDIR /workdir
COPY --from=urls_config_2 /output/urls.yml /workdir/
RUN yq '.' '/workdir/urls.yml' >'/workdir/urls.json' && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/urls.json' '/output/urls.json'

### App ###

FROM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS nodejs_build
USER root
WORKDIR /workdir
COPY ./docker-images/favicons/app/package-lock.json ./docker-images/favicons/app/package.json /workdir/
COPY --from=component_npmconfig /output/.npmrc /root/
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab_nodejs_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline
COPY ./docker-images/favicons/app/tsconfig.json /workdir/
COPY ./docker-images/favicons/app/src/ /workdir/src/
RUN npm run build && \
    npx modclean --patterns default:safe --run --error-halt && \
    npx node-prune && \
    npm prune --production && \
    mkdir --parents '/output' && \
    cp --archive '/workdir/package.json' '/workdir/node_modules' '/workdir/dist' '/output/'

### Prefinal ###

FROM scratch AS homelab_dir
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/
COPY --from=nodejs_build --chown=homelab:homelab --chmod=0444 /output/package.json /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/node_modules/
COPY --from=nodejs_build --chown=homelab:homelab /output/node_modules/ /homelab/node_modules/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/dist/
COPY --from=nodejs_build --chown=homelab:homelab /output/dist/ /homelab/dist/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/imagemagick/
COPY --from=imagemagick_final --chown=homelab:homelab /output/imagemagick/ /homelab/imagemagick/
COPY --from=urls_config_3 --chown=homelab:homelab --chmod=0444 /output/urls.json /homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /homelab/icons/
COPY --chown=homelab:homelab ./docker-images/favicons/app/icons/ /homelab/icons/
COPY --from=entrypoint_rust_build --chown=homelab:homelab --chmod=0100 /output/entrypoint /homelab/

FROM scratch AS prefinal
USER root
WORKDIR /workdir
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0444 /etc/group /etc/passwd /output/etc/
COPY --from=component_user_setup --chown=0:0 --chmod=0400 /etc/shadow /output/etc/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/home/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/share/zoneinfo/
COPY --from=component_tzdata --chown=0:0 /output/usr/share/zoneinfo/ /output/usr/share/zoneinfo/
COPY --from=component_fs_placeholders --chown=0:0 --chmod=1755 /output/empty.d/ /output/usr/bin/
COPY --from=component_healthcheck --chown=0:0 --chmod=0111 /output/healthcheck /output/usr/bin/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/home/homelab/
COPY --from=component_fs_placeholders --chown=homelab:homelab --chmod=1700 /output/empty.d/ /output/homelab/
COPY --from=homelab_dir --chown=homelab:homelab /homelab/ /output/homelab/

### Final ###

FROM gcr.io/distroless/nodejs26-debian13:latest@sha256:351a33934f885827006929ac6195ad0b6dacd860f039285affa9ff7f23daa578 AS final
USER root
RUN --mount=type=bind,from=component_busybox,source=/output/bin/busybox,target=/tmp/busybox,readonly \
    ["/tmp/busybox", "rm", "-rf", "/usr/share/zoneinfo"]
COPY --from=prefinal /output/ /
WORKDIR /homelab
ENV FAVICON_PASSWORD="" \
    HOME="/home/homelab" \
    HOMELAB_CONTAINER_NAME="favicons" \
    HOMELAB_CONTAINER_VARIANT="default" \
    NODE_OPTIONS="--dns-result-order=ipv4first" \
    PATH="/nodejs/bin:/usr/bin:/bin:/homelab/imagemagick/bin:${PATH}" \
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
HEALTHCHECK --interval=10s --start-period=5m --timeout=5s --retries=2 CMD [ "healthcheck", "--endpoint", "{url: 'http://localhost:8080/.health'}" ]
ENTRYPOINT [ "/homelab/entrypoint" ]
CMD []
