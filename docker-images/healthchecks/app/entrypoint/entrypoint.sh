#!/bin/sh
set -euf

printf '%s\n' 'Starting Healthchecks' >&2
exec '/opt/healthchecks/run.sh'
