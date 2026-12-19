package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/start.sh'
	logging.Info("Starting Vaultwarden")
	return process.Exec("/start.sh")
}

func main() {
	entrypoint.Main(run)
}
