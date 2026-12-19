package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/donetick'
	logging.Info("Starting Donetick")
	return process.Exec("/donetick")
}

func main() {
	entrypoint.Main(run)
}
