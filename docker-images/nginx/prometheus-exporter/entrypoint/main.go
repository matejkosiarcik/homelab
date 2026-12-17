package main

import (
	"os"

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
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
