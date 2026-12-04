package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"time"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// busybox chmod 0644 '/homelab/tmpfs/status.txt'
	// log INFO 'Starting migrations'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("starting\n"), 0o644); err != nil {
		return err
	}
	logging.Info("Starting migrations")

	// printf '%s\n' 'Waiting for PostgreSQL' >&2
	// if ! busybox timeout 90s busybox sh -c '
	//     until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
	//         busybox sleep 1
	//     done
	// ' sh '{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'; then
	//     printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
	//     exit 1
	// fi
	fmt.Fprintln(os.Stderr, "Waiting for PostgreSQL")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := healthcheck.Until(ctx, time.Second, true, `{url: "postgres://${POSTGRES_SERVER}:${POSTGRES_PORT}/${POSTGRES_DB}", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tlsServerCACert: "${SSL_CERT_FILE}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}`); err != nil {
		return fmt.Errorf("PostgreSQL did not become available within 90 seconds")
	}

	// printf '%s\n' 'PostgreSQL is available' >&2
	fmt.Fprintln(os.Stderr, "PostgreSQL is available")

	// '/entrypoint.sh' up
	migration := exec.Command("/entrypoint.sh", "up")
	migration.Stdin, migration.Stdout, migration.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := migration.Run(); err != nil {
		return err
	}

	// log INFO 'Finished migrations'
	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	logging.Info("Finished migrations")
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("started\n"), 0o644); err != nil {
		return err
	}

	// exec sleep infinity
	return process.Exec("sleep", "infinity")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(process.ExitCode(err))
	}
}
