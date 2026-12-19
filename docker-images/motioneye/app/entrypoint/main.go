package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/entrypoint.sh'
	logging.Info("Starting motionEye")
	return process.Exec("/entrypoint.sh")
}

func main() {
	entrypoint.Main(run)
}
