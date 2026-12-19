package main

import (
	"fmt"
	"time"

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

	// log INFO 'Waiting for Redis'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "${REDIS_ADDR}", username: "${REDIS_USER}", password: "${REDIS_PASSWORD}", timeout: "5s", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/prometheus-exporter/client.crt", tlsClientKey: "/homelab/certs/redis-client/prometheus-exporter/client.key"}'; then
	//     log ERROR 'Redis did not become available'
	//     exit 1
	// fi
	logging.Info("Waiting for Redis")
	endpoint := `{url: "${REDIS_ADDR}", username: "${REDIS_USER}", password: "${REDIS_PASSWORD}", timeout: "5s", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/prometheus-exporter/client.crt", tlsClientKey: "/homelab/certs/redis-client/prometheus-exporter/client.key"}`
	if err := healthcheck.Until(90*time.Second, endpoint); err != nil {
		return fmt.Errorf("Redis did not become available: %w", err)
	}

	// log INFO 'Redis is available'
	logging.Info("Redis is available")

	// log INFO 'Starting Redis Prometheus exporter'
	// exec redis_exporter
	logging.Info("Starting Redis Prometheus exporter")
	return process.Exec("redis_exporter")
}

func main() {
	entrypoint.Main(run)
}
