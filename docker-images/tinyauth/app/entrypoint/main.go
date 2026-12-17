package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/data'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/homelab/data", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// check_volume_file 'ro' '/homelab/users/users.htpasswd'
	if err := volume.CheckReadOnlyFile("/homelab/users/users.htpasswd"); err != nil {
		return err
	}

	// exec '/usr/bin/tinyauth'
	logging.Info("Starting Tinyauth")
	return process.Exec("/usr/bin/tinyauth")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
