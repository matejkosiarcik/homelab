FROM --platform=$BUILDPLATFORM node:26.15.1-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS error_pages_build
USER root
WORKDIR /workdir
COPY --from=component_npmconfig /output/.npmrc /root/
COPY ./package-lock.json ./package.json /workdir/
# TODO: Remove the wasm workaround after decommissioning Odroid H3 server
# hadolint ignore=DL3016 # The version is read from the locked rolldown dependency
RUN --mount=type=cache,target=/root/.npm,sharing=shared,id=homelab__components_error_pages_error_pages_build_npmcache \
    NODE_OPTIONS=--dns-result-order=ipv4first npm ci --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline && \
    if [ "$(uname --machine)" = 'x86_64' ] && ! grep --quiet --word-regexp 'avx2' '/proc/cpuinfo'; then \
        rolldown_version="$(node --print 'require("./node_modules/rolldown/package.json").version')" && \
        printf '%s\n' "Detected an x86_64 CPU without AVX2; using Rolldown ${rolldown_version}'s WASM binding." && \
        tmpdir="$(mktemp --directory)" && \
        npm install --prefix "${tmpdir}" --no-save --package-lock=false --ignore-scripts --no-audit --no-fund --loglevel=error --force "@rolldown/binding-wasm32-wasi@${rolldown_version}" && \
        copy_missing() { \
            source_dir="$1"; \
            relative_dir="${source_dir#"${tmpdir}/node_modules/"}"; \
            target_dir="./node_modules/${relative_dir}"; \
            if [ ! -e "${target_dir}" ]; then \
                mkdir --parents "$(dirname "${target_dir}")" && \
                cp --recursive "${source_dir}" "${target_dir}" && \
            true; fi; \
        }; \
        for source_dir in "${tmpdir}"/node_modules/*; do \
            if [ ! -d "${source_dir}" ]; then \
                continue && \
            true; fi && \
            case "$(basename "${source_dir}")" in \
                @*) for scoped_dir in "${source_dir}"/*; do \
                    if [ -d "${scoped_dir}" ]; then \
                        copy_missing "${scoped_dir}" && \
                    true; fi && \
                true; done ;; \
                *) copy_missing "${source_dir}" ;; \
            esac && \
        true; done && \
        rm --recursive --force "${tmpdir}" && \
    true; fi
COPY ./eleventy.config.js ./postcss.config.js ./terser.json ./vite.config.ts ./tsconfig.json /workdir/
COPY ./src/ /workdir/src/
RUN if [ "$(uname --machine)" = 'x86_64' ] && ! grep --quiet --word-regexp 'avx2' '/proc/cpuinfo'; then \
        NAPI_RS_FORCE_WASI=error npm run build && \
    true; else \
        npm run build && \
    true; fi && \
    npx modclean --patterns default:safe --run --error-halt && \
    npx node-prune && \
    npm prune --omit=dev && \
    mkdir --parents '/output/dist' && \
    cp --archive '/workdir/dist/out' '/output/dist/'

FROM scratch AS error_pages_final
COPY --from=error_pages_build /output/dist/out/ /output/dist/out/
COPY --from=error_pages_build /workdir/src/_data/errors.yml /output/errors.yml
USER 0
