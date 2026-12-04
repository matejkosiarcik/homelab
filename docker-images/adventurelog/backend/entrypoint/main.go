package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"time"

	"homelab/entrypointutils/process"
	"homelab/entrypointutils/wait"
)

func run() error {
	// printf '%s\n' 'Waiting for PostgreSQL' >&2
	fmt.Fprintln(os.Stderr, "Waiting for PostgreSQL")

	// if ! busybox timeout 90s busybox sh -c '
	//     until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
	//         busybox sleep 1
	//     done
	// ' sh '{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'; then
	//     printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
	//     exit 1
	// fi
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	endpoint := `{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}`
	if err := wait.Until(ctx, time.Second, func(ctx context.Context) error {
		return exec.CommandContext(ctx, "healthcheck", "--endpoint", endpoint).Run()
	}); err != nil {
		return fmt.Errorf("PostgreSQL did not become available within 90 seconds")
	}

	// printf '%s\n' 'PostgreSQL is available' >&2
	fmt.Fprintln(os.Stderr, "PostgreSQL is available")

	// exec '/code/entrypoint.sh' supervisord -c '/etc/supervisor/conf.d/supervisord.conf'
	return process.Exec("/code/entrypoint.sh", "supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
