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

	// exec node '/homelab/dist/main.js'
	logging.Info("Starting PreBudget")
	return process.Exec("node", "/homelab/dist/main.js")
}

func main() {
	entrypoint.Main(run)
}
