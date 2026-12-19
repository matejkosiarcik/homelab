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

	// exec '/usr/bin/minio' server '/data' --address :9000 --console-address :9001
	logging.Info("Starting MinIO Server")
	return process.Exec("/usr/bin/minio", "server", "/data", "--address", ":9000", "--console-address", ":9001")
}

func main() {
	entrypoint.Main(run)
}
