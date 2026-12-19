package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/local/bin/entrypoint.sh'
	logging.Info("Starting Sockpuppet Browser")
	return process.Exec("/usr/local/bin/entrypoint.sh")
}

func main() {
	entrypoint.Main(run)
}
