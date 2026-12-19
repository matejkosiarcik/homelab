package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/app/shopping-list'
	logging.Info("Starting Koffan")
	return process.Exec("/app/shopping-list")
}

func main() {
	entrypoint.Main(run)
}
