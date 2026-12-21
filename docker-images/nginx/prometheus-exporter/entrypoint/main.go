package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// log INFO 'Starting nginx Prometheus exporter'
	// exec nginx-prometheus-exporter --nginx.scrape-uri='unix:/homelab/run/nginx-status-socket/status.sock:/stub_status'
	logging.Info("Starting nginx Prometheus exporter")
	return process.Exec("nginx-prometheus-exporter", "--nginx.scrape-uri=unix:/homelab/run/nginx-status-socket/status.sock:/stub_status")
}

func main() {
	entrypoint.Main(run)
}
