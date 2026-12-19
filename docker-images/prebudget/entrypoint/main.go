package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec node '/homelab/dist/main.js'
	logging.Info("Starting PreBudget")
	return process.Exec("node", "/homelab/dist/main.js")
}

func main() {
	entrypoint.Main(run)
}
