#!/bin/sh
set -euf

exec '/docker-entrypoint.sh' python './changedetection.py' -d '/datastore' "${@}"
