package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/nodejs/bin/node' '/homelab/dist/main.js'
	logging.Info("Starting OwnTracks Decryptor")
	return process.Exec("/nodejs/bin/node", "/homelab/dist/main.js")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
