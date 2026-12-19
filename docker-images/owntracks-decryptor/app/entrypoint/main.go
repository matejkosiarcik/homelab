package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/nodejs/bin/node' '/homelab/dist/main.js'
	logging.Info("Starting OwnTracks Decryptor")
	return process.Exec("/nodejs/bin/node", "/homelab/dist/main.js")
}

func main() {
	entrypoint.Main(run)
}
