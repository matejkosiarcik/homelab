package main

import (
	"fmt"
	"os"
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
	// ' sh '{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'; then
	//     log ERROR 'Redis did not become available'
	//     exit 1
	// fi
	logging.Info("Waiting for Redis")
	if err := healthcheck.Until(90*time.Second, `{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}`); err != nil {
		return fmt.Errorf("Redis did not become available")
	}

	// log INFO 'Redis is available'
	logging.Info("Redis is available")

	// exec ncp --listen 0.0.0.0:8080 --redis-address 'rediss://redis:6379' --redis-password "${REDIS_PASSWORD}"
	password, ok := os.LookupEnv("REDIS_PASSWORD")
	if !ok {
		return fmt.Errorf("REDIS_PASSWORD is unset")
	}
	logging.Info("Starting npm cache")
	return process.Exec("ncp", "--listen", "0.0.0.0:8080", "--redis-address", "rediss://redis:6379", "--redis-password", password)
}

func main() {
	entrypoint.Main(run)
}
