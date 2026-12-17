package main

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"syscall"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}

	// apache_host='apache'
	// if [ "${HOMELAB_CONTAINER_VARIANT-}" != '' ] && [ "${HOMELAB_CONTAINER_VARIANT}" != 'default' ]; then
	//     apache_host="${apache_host}-${HOMELAB_CONTAINER_VARIANT}"
	// fi
	host := "apache"
	if variant := os.Getenv("HOMELAB_CONTAINER_VARIANT"); variant != "" && variant != "default" {
		host += "-" + variant
	}

	// APACHE_STATUS_HOST="${apache_host}"
	// export APACHE_STATUS_HOST
	if err := os.Setenv("APACHE_STATUS_HOST", host); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Checking Apache status endpoint availability'
	logging.Info("Checking Apache status endpoint availability")

	// if [ "${PROXY_PROMETHEUS_PASSWORD+x}" != 'x' ]; then
	//     log ERROR 'Could not read PROXY_PROMETHEUS_PASSWORD: environment variable is not set'
	//     exit 1
	// fi
	// endpoint='{url: "https://${APACHE_STATUS_HOST}/.apache/status?auto", basicAuthUsername: "prometheus", basicAuthPassword: "${PROXY_PROMETHEUS_PASSWORD}", insecure: true, noRedirect: true, status: "100-399", timeout: "5s"}'
	// if [ -z "${PROXY_PROMETHEUS_PASSWORD}" ]; then
	//     endpoint='{url: "https://prometheus:@${APACHE_STATUS_HOST}/.apache/status?auto", insecure: true, noRedirect: true, status: "100-399", timeout: "5s"}'
	// fi
	// if timeout 120s sh -c '
	//     set -euf
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh "${endpoint}"; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR 'Timeout error: Apache status endpoint did not become available'
	//     exit "${timeout_status}"
	// fi
	password, ok := os.LookupEnv("PROXY_PROMETHEUS_PASSWORD")
	if !ok {
		logging.Error("Could not read PROXY_PROMETHEUS_PASSWORD: environment variable is not set")
		return 1
	}
	endpoint := `{url: "https://${APACHE_STATUS_HOST}/.apache/status?auto", basicAuthUsername: "prometheus", basicAuthPassword: "${PROXY_PROMETHEUS_PASSWORD}", insecure: true, noRedirect: true, status: "100-399", timeout: "5s"}`
	if password == "" {
		endpoint = `{url: "https://prometheus:@${APACHE_STATUS_HOST}/.apache/status?auto", insecure: true, noRedirect: true, status: "100-399", timeout: "5s"}`
	}
	if err := healthcheck.Until(120*time.Second, endpoint); err != nil {
		logging.Error("Timeout error: Apache status endpoint did not become available")
		return 124
	}

	// log INFO 'Apache status endpoint is available'
	logging.Info("Apache status endpoint is available")

	// trap 'exit 0' TERM
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM)
	defer stop()

	// log INFO 'Starting Apache Prometheus exporter'
	// prometheus-apache-exporter --insecure --scrape_uri="https://prometheus:${PROXY_PROMETHEUS_PASSWORD}@${apache_host}/.apache/status?auto" &
	// program_pid="${!}"
	// wait "${program_pid}"
	logging.Info("Starting Apache Prometheus exporter")
	_, done, err := process.Start("prometheus-apache-exporter", "--insecure", "--scrape_uri=https://prometheus:"+password+"@"+host+"/.apache/status?auto")
	if err != nil {
		logging.Error(err.Error())
		return 1
	}

	select {
	case <-ctx.Done():
		return 0
	case err := <-done:
		return process.ExitCode(err)
	}
}

func main() {
	os.Exit(run())
}
