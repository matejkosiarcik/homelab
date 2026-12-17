#!/bin/sh
set -euf

printf '%s\n' 'Starting Sockpuppet Browser' >&2
exec '/usr/local/bin/entrypoint.sh'
