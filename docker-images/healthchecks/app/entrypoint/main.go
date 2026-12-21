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

	// exec '/opt/healthchecks/run.sh'
	logging.Info("Starting Healthchecks")
	return process.Exec("/opt/healthchecks/run.sh")
}

func main() {
	entrypoint.Main(run)
}
