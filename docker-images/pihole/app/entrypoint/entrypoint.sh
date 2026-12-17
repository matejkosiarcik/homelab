#!/bin/sh
set -euf

printf '%s\n' 'Starting Pi-hole' >&2
exec start.sh
