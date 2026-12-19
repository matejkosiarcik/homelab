package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/app/gotify-app' serve
	logging.Info("Starting Gotify")
	return process.Exec("/app/gotify-app", "serve")
}

func main() {
	entrypoint.Main(run)
}
