package main

import (
	"context"
	"fmt"
	"os"
	"strings"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/process"
)

func run() error {
	// RP_PROBE_ADDRESS="${RP_DB_URL#jdbc:postgresql://}"
	// RP_PROBE_ADDRESS="${RP_PROBE_ADDRESS%%\?*}"
	// export RP_PROBE_ADDRESS
	database, ok := os.LookupEnv("RP_DB_URL")
	if !ok {
		return fmt.Errorf("RP_DB_URL is unset")
	}
	address, _, _ := strings.Cut(strings.TrimPrefix(database, "jdbc:postgresql://"), "?")
	if err := os.Setenv("RP_PROBE_ADDRESS", address); err != nil {
		return err
	}

	// printf '%s\n' 'Waiting for PostgreSQL' >&2
	// if ! busybox timeout 90s busybox sh -c '
	//     until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
	//         busybox sleep 1
	//     done
	// ' sh '{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client.key"}'; then
	//     printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
	//     exit 1
	// fi
	fmt.Fprintln(os.Stderr, "Waiting for PostgreSQL")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := healthcheck.Until(ctx, time.Second, true, `{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client.key"}`); err != nil {
		return fmt.Errorf("PostgreSQL did not become available within 90 seconds")
	}

	// printf '%s\n' 'PostgreSQL is available' >&2
	fmt.Fprintln(os.Stderr, "PostgreSQL is available")

	// exec '/bin/sh' -c 'exec java ${JAVA_OPTS} -jar "${APP_DIR}"/service-jobs-*exec.jar'
	return process.Exec("/bin/sh", "-c", `exec java ${JAVA_OPTS} -jar "${APP_DIR}"/service-jobs-*exec.jar`)
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
