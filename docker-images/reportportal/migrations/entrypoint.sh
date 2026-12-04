#!/bin/sh
set -euf

exec '/entrypoint.sh' up "${@}"
