package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// log INFO 'Starting nginx Prometheus exporter'
	// exec nginx-prometheus-exporter --nginx.scrape-uri='unix:/homelab/run/nginx-status-socket/status.sock:/stub_status'
	logging.Info("Starting nginx Prometheus exporter")
	return process.Exec("nginx-prometheus-exporter", "--nginx.scrape-uri=unix:/homelab/run/nginx-status-socket/status.sock:/stub_status")
}

func main() {
	entrypoint.Main(run)
}
