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

	// log INFO 'Waiting for PostgreSQL and Redis'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" --endpoint "${2}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "postgres://postgres:5432/database", username: "postgres", password: "${PGPASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}' '{url: "rediss://redis:6379", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'; then
	//     log ERROR 'PostgreSQL and Redis did not become available within 90 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for PostgreSQL and Redis")
	postgres := `{url: "postgres://postgres:5432/database", username: "postgres", password: "${PGPASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}`
	redis := `{url: "rediss://redis:6379", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}`
	if err := healthcheck.Until(90*time.Second, postgres, redis); err != nil {
		return fmt.Errorf("PostgreSQL and Redis did not become available within 90 seconds")
	}

	// log INFO 'PostgreSQL and Redis are available'
	logging.Info("PostgreSQL and Redis are available")

	// exec '/nodejs/bin/node' '/homelab/dist/main.js'
	logging.Info("Starting GitCache")
	return process.Exec("/nodejs/bin/node", "/homelab/dist/main.js")
}

func main() {
	entrypoint.Main(run)
}
