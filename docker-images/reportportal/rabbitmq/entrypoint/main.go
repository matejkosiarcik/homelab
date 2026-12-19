package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/opt/bitnami/scripts/rabbitmq/entrypoint.sh' '/opt/bitnami/scripts/rabbitmq/run.sh'
	logging.Info("Starting ReportPortal RabbitMQ")
	return process.Exec("/opt/bitnami/scripts/rabbitmq/entrypoint.sh", "/opt/bitnami/scripts/rabbitmq/run.sh")
}

func main() {
	entrypoint.Main(run)
}
