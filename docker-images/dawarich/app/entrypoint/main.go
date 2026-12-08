package main

import (
	"context"
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/var/app/public'
	// check_volume_directory 'rw' '/var/app/storage'
	// check_volume_directory 'rw' '/var/app/tmp/imports/watched'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/var/app/public", "/var/app/storage", "/var/app/tmp/imports/watched", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// REDIS_URL="rediss://:${REDIS_PASSWORD}@redis:6379"
	// export REDIS_URL
	password, ok := os.LookupEnv("REDIS_PASSWORD")
	if !ok {
		return fmt.Errorf("REDIS_PASSWORD unset")
	}
	if err := os.Setenv("REDIS_URL", "rediss://:"+password+"@redis:6379"); err != nil {
		return err
	}

	// log INFO 'Waiting for PostgreSQL and Redis'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" --endpoint "${2}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "postgres://${DATABASE_HOST}:${DATABASE_PORT}/${DATABASE_NAME}", username: "${DATABASE_USERNAME}", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}' '{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'; then
	//     log ERROR 'PostgreSQL and Redis did not become available'
	//     exit 1
	// fi
	logging.Info("Waiting for PostgreSQL and Redis")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	postgres := `{url: "postgres://${DATABASE_HOST}:${DATABASE_PORT}/${DATABASE_NAME}", username: "${DATABASE_USERNAME}", password: "${DATABASE_PASSWORD}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}`
	redis := `{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}`
	if err := healthcheck.Until(ctx, time.Second, true, postgres, redis); err != nil {
		return fmt.Errorf("PostgreSQL and Redis did not become available")
	}

	// log INFO 'PostgreSQL and Redis are available'
	logging.Info("PostgreSQL and Redis are available")

	// if [ "${MODE}" = sidekiq ]; then
	//     log INFO 'Waiting for Dawarich app'
	//     if ! timeout 180s sh -c '
	//         until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//             sleep 1
	//         done
	//     ' sh '{url: "http://app-main:3000/api/v1/health", bodyJSON: ".status == \"ok\""}'; then
	//         log ERROR 'Dawarich app did not become available'
	//         exit 1
	//     fi
	//     log INFO 'Dawarich app is available'
	// fi
	if os.Getenv("MODE") == "sidekiq" {
		logging.Info("Waiting for Dawarich app")
		appCtx, appCancel := context.WithTimeout(context.Background(), 180*time.Second)
		defer appCancel()
		if err := healthcheck.Until(appCtx, time.Second, true, `{url: "http://app-main:3000/api/v1/health", bodyJSON: '.status == "ok"'}`); err != nil {
			return fmt.Errorf("Dawarich app did not become available")
		}
		logging.Info("Dawarich app is available")
	}

	// mkdir -p '/var/app/db'
	// cp -R '/homelab/original/var/app/db/.' '/var/app/db'
	if err := files.CopyDirectoryContents("/homelab/original/var/app/db", "/var/app/db"); err != nil {
		return err
	}

	// if [ "${MODE}" = app ]; then
	//     exec bash './docker/web-entrypoint.sh' './bin/dev' server -p 3000 -b ::
	// elif [ "${MODE}" = sidekiq ]; then
	//     exec bash './docker/sidekiq-entrypoint.sh' sidekiq
	// else
	//     log ERROR "$(printf 'Unknown mode %s' "${MODE}")"
	//     exit 1
	// fi
	mode, ok := os.LookupEnv("MODE")
	if !ok {
		return fmt.Errorf("MODE unset")
	}
	switch mode {
	case "app":
		return process.Exec("bash", "./docker/web-entrypoint.sh", "./bin/dev", "server", "-p", "3000", "-b", "::")
	case "sidekiq":
		return process.Exec("bash", "./docker/sidekiq-entrypoint.sh", "sidekiq")
	default:
		return fmt.Errorf("Unknown mode %s", mode)
	}
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
