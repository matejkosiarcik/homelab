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

	// exec '/homelab/python-vendor/bin/libretranslate' --host 0.0.0.0 --port 5000 --ssl --debug --metrics
	logging.Info("Starting LibreTranslate")
	return process.Exec("/homelab/python-vendor/bin/libretranslate", "--host", "0.0.0.0", "--port", "5000", "--ssl", "--debug", "--metrics")
}

func main() {
	entrypoint.Main(run)
}
