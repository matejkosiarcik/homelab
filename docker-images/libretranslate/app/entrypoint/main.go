package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/homelab/python-vendor/bin/libretranslate' --host 0.0.0.0 --port 5000 --ssl --debug --metrics
	logging.Info("Starting LibreTranslate")
	return process.Exec("/homelab/python-vendor/bin/libretranslate", "--host", "0.0.0.0", "--port", "5000", "--ssl", "--debug", "--metrics")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
