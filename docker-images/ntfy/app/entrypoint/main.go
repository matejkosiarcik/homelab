package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/ntfy' serve
	logging.Info("Starting ntfy")
	return process.Exec("/usr/bin/ntfy", "serve")
}

func main() {
	entrypoint.Main(run)
}
