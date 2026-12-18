package main

import (
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// log INFO 'Waiting for the Healthchecks app'
	// if ! timeout 60s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh "{url: 'http://app:8000/api/v3/status', status: '200,400'}"; then
	//     log ERROR 'Healthchecks app did not become available within 60 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for the Healthchecks app")
	endpoint := `{url: 'http://app:8000/api/v3/status', status: '200,400'}`
	if err := healthcheck.Until(60*time.Second, endpoint); err != nil {
		return fmt.Errorf("Healthchecks app did not become available within 60 seconds: %w", err)
	}

	// log INFO 'Healthchecks app is ready'
	logging.Info("Healthchecks app is ready")

	// exec '/nodejs/bin/node' '/homelab/dist/main.js'
	logging.Info("Starting Healthchecks setup")
	return process.Exec("/nodejs/bin/node", "/homelab/dist/main.js")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
