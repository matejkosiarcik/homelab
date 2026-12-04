#!/bin/sh
set -euf

exec '/code/entrypoint.sh' supervisord -c '/etc/supervisor/conf.d/supervisord.conf' "${@}"
