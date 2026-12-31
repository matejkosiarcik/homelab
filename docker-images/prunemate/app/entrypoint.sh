#!/bin/sh
set -eu

: "${PRUNEMATE_API_KEY:?PRUNEMATE_API_KEY must be set}"
: "${PRUNEMATE_AUTH_PASSWORD_HASH:?PRUNEMATE_AUTH_PASSWORD_HASH must be set}"
: "${PRUNEMATE_SECRET:?PRUNEMATE_SECRET must be set}"

stunnel /homelab/stunnel.conf &
exec python3 /app/prunemate.py
