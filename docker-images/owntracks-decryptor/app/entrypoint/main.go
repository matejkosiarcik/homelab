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

	// exec '/nodejs/bin/node' '/homelab/dist/main.js'
	logging.Info("Starting OwnTracks Decryptor")
	return process.Exec("/nodejs/bin/node", "/homelab/dist/main.js")
}

func main() {
	entrypoint.Main(run)
}
