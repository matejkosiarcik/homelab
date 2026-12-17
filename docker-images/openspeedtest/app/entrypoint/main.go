package main

import (
	"os"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// log INFO 'Checking container mount points'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	// check_volume_directory 'rw' '/etc/nginx/conf.d'
	logging.Info("Checking container mount points")
	if err := volume.CheckWritableDirectories("/homelab/logs/healthcheck", "/etc/nginx/conf.d"); err != nil {
		return err
	}

	// log INFO 'Restoring runtime directories'
	// cp -R '/homelab/original/etc/nginx/conf.d/.' '/etc/nginx/conf.d'
	logging.Info("Restoring runtime directories")
	if err := files.CopyDirectoryContents("/homelab/original/etc/nginx/conf.d", "/etc/nginx/conf.d"); err != nil {
		return err
	}

	// log INFO 'Executing original entrypoint'
	// exec '/bin/sh' '/homelab/app/docker-entrypoint.sh' '/homelab/app/entrypoint.sh'
	logging.Info("Executing original entrypoint")
	logging.Info("Starting OpenSpeedTest")
	return process.Exec("/bin/sh", "/homelab/app/docker-entrypoint.sh", "/homelab/app/entrypoint.sh")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
