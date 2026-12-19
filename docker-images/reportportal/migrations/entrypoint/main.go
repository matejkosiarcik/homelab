package main

import (
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/status"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// chmod 0644 '/homelab/tmpfs/status.txt'
	if err := status.Starting(); err != nil {
		return err
	}

	// printf '%s\n' 'Waiting for PostgreSQL' >&2
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'; then
	//     printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
	//     exit 1
	// fi
	fmt.Fprintln(os.Stderr, "Waiting for PostgreSQL")
	if err := healthcheck.Until(90*time.Second, `{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}`); err != nil {
		return fmt.Errorf("PostgreSQL did not become available within 90 seconds")
	}

	// printf '%s\n' 'PostgreSQL is available' >&2
	fmt.Fprintln(os.Stderr, "PostgreSQL is available")

	// '/entrypoint.sh' up
	logging.Info("Starting ReportPortal migrations")
	if err := process.Run("/entrypoint.sh", "up"); err != nil {
		return err
	}

	// log INFO 'Finished migrations'
	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	logging.Info("Finished migrations")
	if err := status.Started(); err != nil {
		return err
	}

	// exec sleep infinity
	process.SleepForever()
	return nil
}

func main() {
	entrypoint.MainWithExitCode(run)
}
