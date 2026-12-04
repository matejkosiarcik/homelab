#!/bin/sh
set -euf

exec '/opt/healthchecks/run.sh' "${@}"
