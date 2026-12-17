package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/dotnet' '/app/Rnwood.Smtp4dev.dll'
	logging.Info("Starting smtp4dev")
	return process.Exec("/usr/bin/dotnet", "/app/Rnwood.Smtp4dev.dll")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
