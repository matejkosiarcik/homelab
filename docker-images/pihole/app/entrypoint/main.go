package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func main() {
	// exec start.sh
	logging.Info("Starting Pi-hole")
	if err := process.Exec("start.sh"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
