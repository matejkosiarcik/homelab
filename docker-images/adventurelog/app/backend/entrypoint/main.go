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

	// printf '%s\n' 'Waiting for PostgreSQL' >&2
	fmt.Fprintln(os.Stderr, "Waiting for PostgreSQL")

	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}'; then
	//     printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
	//     exit 1
	// fi
	endpoint := `{url: "postgres://${PGHOST}:${PGPORT:-5432}/${PGDATABASE}", username: "${PGUSER}", password: "${PGPASSWORD}", tlsServerCACert: "${PGSSLROOTCERT}", tlsClientCert: "${PGSSLCERT}", tlsClientKey: "${PGSSLKEY}"}`
	if err := healthcheck.Until(90*time.Second, endpoint); err != nil {
		return fmt.Errorf("PostgreSQL did not become available within 90 seconds")
	}

	// printf '%s\n' 'PostgreSQL is available' >&2
	fmt.Fprintln(os.Stderr, "PostgreSQL is available")

	// exec '/code/entrypoint.sh' supervisord -c '/etc/supervisor/conf.d/supervisord.conf'
	logging.Info("Starting AdventureLog backend")
	return process.Exec("/code/entrypoint.sh", "supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf")
}

func main() {
	entrypoint.Main(run)
}
