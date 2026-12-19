package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/run.sh'
	logging.Info("Starting Grafana")
	return process.Exec("/run.sh")
}

func main() {
	entrypoint.Main(run)
}
