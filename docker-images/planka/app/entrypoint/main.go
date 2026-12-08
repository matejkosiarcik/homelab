package main

import (
	"context"
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/app/data'
	// check_volume_directory 'rw' '/app/logs'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/app/data", "/app/logs", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// DATABASE_URL="postgresql://postgres:${DATABASE_PASSWORD}@postgres/database"
	// export DATABASE_URL
	password, ok := os.LookupEnv("DATABASE_PASSWORD")
	if !ok {
		return fmt.Errorf("DATABASE_PASSWORD is unset")
	}
	if err := os.Setenv("DATABASE_URL", "postgresql:"+"//postgres:"+password+"@postgres/database"); err != nil {
		return err
	}

	// log INFO 'Waiting for PostgreSQL'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "postgres://postgres/database", username: "postgres", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}'; then
	//     log ERROR 'PostgreSQL did not become available'
	//     exit 1
	// fi
	logging.Info("Waiting for PostgreSQL")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := healthcheck.Until(ctx, time.Second, true, `{url: "postgres://postgres/database", username: "postgres", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}`); err != nil {
		return fmt.Errorf("PostgreSQL did not become available")
	}

	// log INFO 'PostgreSQL is available'
	logging.Info("PostgreSQL is available")

	// exec '/usr/local/bin/docker-entrypoint.sh' './start.sh'
	return process.Exec("/usr/local/bin/docker-entrypoint.sh", "./start.sh")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
