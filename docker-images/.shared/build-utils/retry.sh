#!/bin/sh

set -u

case "${1:-}" in
    --times=*) attempts="${1#--times=}"; shift ;;
    *) printf 'Expected --times\n' >&2; exit 2 ;;
esac
case "${1:-}" in
    --delay=*) delay="${1#--delay=}"; shift ;;
    *) printf 'Expected --delay\n' >&2; exit 2 ;;
esac
if [ "${1:-}" != '--' ]; then
    printf 'Expected -- before command\n' >&2
    exit 2
fi
shift

attempt=1
while :; do
    if "$@"; then
        exit 0
    else
        status=$?
    fi
    if [ "$attempt" -ge "$attempts" ]; then
        exit "$status"
    fi
    printf 'Command failed with status %s, retrying in %s seconds\n' "$status" "$delay" >&2
    sleep "$delay"
    attempt=$((attempt + 1))
done
