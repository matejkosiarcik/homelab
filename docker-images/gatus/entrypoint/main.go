package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/gatus'
	return process.Exec("/usr/bin/gatus")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
