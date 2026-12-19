package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/app/vikunja/vikunja'
	logging.Info("Starting Vikunja")
	return process.Exec("/app/vikunja/vikunja")
}

func main() {
	entrypoint.Main(run)
}
