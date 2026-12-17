#!/bin/sh
set -euf

printf '%s\n' 'Starting ReportPortal RabbitMQ' >&2
exec '/opt/bitnami/scripts/rabbitmq/entrypoint.sh' '/opt/bitnami/scripts/rabbitmq/run.sh'
