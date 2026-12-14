package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/data'
	// check_volume_directory 'rw' '/homelab/cache'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	// check_volume_directory 'rw' '/homelab/tmpfs'
	if err := volume.CheckWritableDirectories("/homelab/data", "/homelab/cache", "/homelab/logs/healthcheck", "/homelab/tmpfs"); err != nil {
		return err
	}

	// mkdir -m 0700 '/homelab/tmpfs/dynamic'
	if err := os.Mkdir("/homelab/tmpfs/dynamic", 0o700); err != nil {
		return fmt.Errorf("create dynamic directory: %w", err)
	}

	// log INFO 'Validating SmokePing configuration'
	logging.Info("Validating SmokePing configuration")

	// smokeping --check
	if err := process.Run("smokeping", "--check"); err != nil {
		return err
	}

	// log INFO 'SmokePing configuration is valid'
	logging.Info("SmokePing configuration is valid")

	// log INFO 'Starting SmokePing'
	logging.Info("Starting SmokePing")

	// exec smokeping --nodaemon --logfile=/dev/stderr
	return process.Exec("smokeping", "--nodaemon", "--logfile=/dev/stderr")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
