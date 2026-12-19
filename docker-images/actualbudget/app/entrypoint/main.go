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

	// exec '/nodejs/bin/node' '/homelab/app/app.js'
	logging.Info("Starting ActualBudget")
	return process.Exec("/nodejs/bin/node", "/homelab/app/app.js")
}

func main() {
	entrypoint.Main(run)
}
