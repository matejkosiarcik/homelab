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

	// exec '/usr/bin/node_exporter' '--path.rootfs=/host'
	logging.Info("Starting Node Exporter")
	return process.Exec("/usr/bin/node_exporter", "--path.rootfs=/host")
}

func main() {
	entrypoint.Main(run)
}
