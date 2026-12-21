package main

import (
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/endpoint"
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// log INFO 'Waiting for OpenSearch'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}'; then
	//     log ERROR 'OpenSearch did not become available within 90 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for OpenSearch")
	searchEndpoint := `{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}`
	if err := healthcheck.Until(90*time.Second, searchEndpoint); err != nil {
		return fmt.Errorf("OpenSearch did not become available within 90 seconds")
	}

	// log INFO 'OpenSearch is available'
	logging.Info("OpenSearch is available")

	// AMQP_PROBE_ADDRESS="${AMQP_URL#*://}"
	// AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS%%/*}"
	// AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS%%\?*}"
	// AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS%%\#*}"
	// AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS##*@}"
	// case "${AMQP_URL}" in
	//     amqps://*) AMQP_PROBE_PORT=5671 ;;
	//     *) AMQP_PROBE_PORT=5672 ;;
	// esac
	// case "${AMQP_PROBE_ADDRESS}" in
	//     \[*\]) AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS}:${AMQP_PROBE_PORT}" ;;
	//     *:*) ;;
	//     *) AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS}:${AMQP_PROBE_PORT}" ;;
	// esac
	// export AMQP_PROBE_ADDRESS
	amqp, ok := os.LookupEnv("AMQP_URL")
	if !ok {
		return fmt.Errorf("AMQP_URL is unset")
	}
	address := endpoint.TCPAddress(amqp, "amqps", "5672", "5671")
	if err := os.Setenv("AMQP_PROBE_ADDRESS", address); err != nil {
		return err
	}

	// log INFO 'Waiting for RabbitMQ'
	// if ! timeout 180s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "tcp://${AMQP_PROBE_ADDRESS}"}'; then
	//     log ERROR 'RabbitMQ did not become available within 180 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for RabbitMQ")
	if err := healthcheck.Until(180*time.Second, `{url: "tcp://${AMQP_PROBE_ADDRESS}"}`); err != nil {
		return fmt.Errorf("RabbitMQ did not become available within 180 seconds")
	}

	// log INFO 'RabbitMQ is available'
	logging.Info("RabbitMQ is available")

	// exec '/venv/bin/python' 'app/main.py'
	logging.Info("Starting ReportPortal Analyzer")
	return process.Exec("/venv/bin/python", "app/main.py")
}

func main() {
	entrypoint.Main(run)
}
