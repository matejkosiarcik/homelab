package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/opt/healthchecks/run.sh'
	logging.Info("Starting Healthchecks")
	return process.Exec("/opt/healthchecks/run.sh")
}

func main() {
	entrypoint.Main(run)
}
