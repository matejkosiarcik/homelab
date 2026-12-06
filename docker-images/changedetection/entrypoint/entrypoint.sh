#!/bin/sh
set -euf

if [ -n "${PLAYWRIGHT_DRIVER_URL:-}" ]; then
    PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_DRIVER_URL#*://}"
    PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%/*}"
    PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%\?*}"
    PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%\#*}"
    PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS##*@}"
    case "${PLAYWRIGHT_DRIVER_URL}" in
        wss://*) PLAYWRIGHT_PROBE_PORT=443 ;;
        *) PLAYWRIGHT_PROBE_PORT=80 ;;
    esac
    case "${PLAYWRIGHT_PROBE_ADDRESS}" in
        \[*\]) PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS}:${PLAYWRIGHT_PROBE_PORT}" ;;
        *:*) ;;
        *) PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS}:${PLAYWRIGHT_PROBE_PORT}" ;;
    esac
    export PLAYWRIGHT_PROBE_ADDRESS

    printf '%s\n' 'Waiting for Playwright browser' >&2
    # shellcheck disable=SC2016
    if ! timeout 90s sh -c '
        until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
            sleep 1
        done
    ' sh '{url: "tcp://${PLAYWRIGHT_PROBE_ADDRESS}"}'; then
        printf '%s\n' 'Playwright browser did not become available within 90 seconds' >&2
        exit 1
    fi
    printf '%s\n' 'Playwright browser is available' >&2
fi

exec '/docker-entrypoint.sh' python './changedetection.py' -d '/datastore'
