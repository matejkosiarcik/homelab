#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

printf '%s\n' 'Starting ReportPortal RabbitMQ' >&2
exec '/opt/bitnami/scripts/rabbitmq/entrypoint.sh' '/opt/bitnami/scripts/rabbitmq/run.sh'
