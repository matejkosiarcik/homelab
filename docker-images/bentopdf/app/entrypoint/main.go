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

	// exec nginx -e stderr -g 'daemon off;'
	logging.Info("Starting BentoPDF Nginx")
	return process.Exec("nginx", "-e", "stderr", "-g", "daemon off;")
}

func main() {
	entrypoint.Main(run)
}
