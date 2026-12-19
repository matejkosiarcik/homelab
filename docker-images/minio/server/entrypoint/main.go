package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/minio' server '/data' --address :9000 --console-address :9001
	logging.Info("Starting MinIO Server")
	return process.Exec("/usr/bin/minio", "server", "/data", "--address", ":9000", "--console-address", ":9001")
}

func main() {
	entrypoint.Main(run)
}
