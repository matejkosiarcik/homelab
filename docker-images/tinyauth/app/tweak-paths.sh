#!/bin/sh
set -euf

tmpdir="$(mktemp -d)"
trap 'rm --recursive --force "${tmpdir}"' EXIT

# Strip the public prefix before routing and prefix login redirects and health checks
find './internal' './cmd' -type f -name '*.go' ! -name '*_test.go' >"${tmpdir}/backend-files"
while IFS= read -r file; do
    sed --regexp-extended \
        --expression 's~(app\.router\.Handler\(\))~http.StripPrefix("/tinyauth", \1)~g' \
        --expression 's~%s/(login|unauthorized|error)([^[:alnum:]-]|$)~%s/tinyauth/\1\2~g' \
        --expression 's~"(/api/healthz)"~"/tinyauth\1"~g' \
        <"${file}" | sponge "${file}"
done <"${tmpdir}/backend-files"

# Prefix frontend routes, navigation, and API requests
find './frontend/src' -type f \( -name '*.ts' -o -name '*.tsx' \) >"${tmpdir}/frontend-files"
while IFS= read -r file; do
    sed --regexp-extended \
        --expression 's~([^[:alnum:]./\\])/(api|login|logout|continue|totp|forgot-password|unauthorized|error|oidc)([^[:alnum:]-]|$)~\1/tinyauth/\2\3~g' \
        --expression 's~(path|to)="/"~\1="/tinyauth/"~g' \
        --expression 's~navigate\("/"\)~navigate("/tinyauth/")~g' \
        <"${file}" | sponge "${file}"
done <"${tmpdir}/frontend-files"

# Prefix icon paths in the web manifest
find './frontend' -type f -name '*.webmanifest' >"${tmpdir}/manifest-files"
while IFS= read -r file; do
    sed 's~"src": "/~"src": "/tinyauth/~g' <"${file}" | sponge "${file}"
done <"${tmpdir}/manifest-files"
