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
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}'; then
	//     printf '%s\n' 'PostgreSQL did not become available within 90 seconds' >&2
	//     exit 1
	// fi
	fmt.Fprintln(os.Stderr, "Waiting for PostgreSQL")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := healthcheck.Until(ctx, time.Second, true, `{url: "postgres://${RP_PROBE_ADDRESS}", username: "${RP_DB_USER}", password: "${RP_DB_PASS}", tlsServerCACert: "/homelab/certs/postgres-server/postgres.crt", tlsClientCert: "/homelab/certs/postgres-client/postgres-client.crt", tlsClientKey: "/homelab/certs/postgres-client/postgres-client.key"}`); err != nil {
		return fmt.Errorf("PostgreSQL did not become available within 90 seconds")
	}

	// printf '%s\n' 'PostgreSQL is available' >&2
	fmt.Fprintln(os.Stderr, "PostgreSQL is available")

	// printf '%s\n' 'Waiting for RabbitMQ' >&2
	// if ! timeout 180s sh -c '
	//     until healthcheck --endpoint "${1}" --endpoint "${2}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "tcp://${RP_AMQP_HOST}:${RP_AMQP_PORT}"}' '{url: "http://${RP_AMQP_HOST}:${RP_AMQP_APIPORT}/api/overview", basicAuthUsername: "${RP_AMQP_APIUSER}", basicAuthPassword: "${RP_AMQP_APIPASS}"}'; then
	//     printf '%s\n' 'RabbitMQ did not become available within 180 seconds' >&2
	//     exit 1
	// fi
	fmt.Fprintln(os.Stderr, "Waiting for RabbitMQ")
	rabbitCtx, rabbitCancel := context.WithTimeout(context.Background(), 180*time.Second)
	defer rabbitCancel()
	if err := healthcheck.Until(rabbitCtx, time.Second, true, `{url: "tcp://${RP_AMQP_HOST}:${RP_AMQP_PORT}"}`, `{url: "http://${RP_AMQP_HOST}:${RP_AMQP_APIPORT}/api/overview", basicAuthUsername: "${RP_AMQP_APIUSER}", basicAuthPassword: "${RP_AMQP_APIPASS}"}`); err != nil {
		return fmt.Errorf("RabbitMQ did not become available within 180 seconds")
	}

	// printf '%s\n' 'RabbitMQ is available' >&2
	fmt.Fprintln(os.Stderr, "RabbitMQ is available")

	// printf '%s\n' 'Waiting for ReportPortal jobs' >&2
	// if ! timeout 180s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "${RP_JOBS_BASEURL}/health"}'; then
	//     printf '%s\n' 'ReportPortal jobs did not become available within 180 seconds' >&2
	//     exit 1
	// fi
	fmt.Fprintln(os.Stderr, "Waiting for ReportPortal jobs")
	jobsCtx, jobsCancel := context.WithTimeout(context.Background(), 180*time.Second)
	defer jobsCancel()
	if err := healthcheck.Until(jobsCtx, time.Second, true, `{url: "${RP_JOBS_BASEURL}/health"}`); err != nil {
		return fmt.Errorf("ReportPortal jobs did not become available within 180 seconds")
	}

	// printf '%s\n' 'ReportPortal jobs is available' >&2
	fmt.Fprintln(os.Stderr, "ReportPortal jobs is available")

	// exec sh -c 'java ${JAVA_OPTS} -jar "${APP_DIR}"/service-api-*exec.jar'
	return process.Exec("sh", "-c", `java ${JAVA_OPTS} -jar "${APP_DIR}"/service-api-*exec.jar`)
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
