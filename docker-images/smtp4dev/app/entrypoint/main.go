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

	// exec '/usr/bin/dotnet' '/app/Rnwood.Smtp4dev.dll'
	logging.Info("Starting smtp4dev")
	return process.Exec("/usr/bin/dotnet", "/app/Rnwood.Smtp4dev.dll")
}

func main() {
	entrypoint.Main(run)
}
