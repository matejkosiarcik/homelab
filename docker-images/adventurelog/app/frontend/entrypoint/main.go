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
	// log INFO 'Waiting for AdventureLog backend'
	// if ! timeout 300s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "${PUBLIC_SERVER_URL}"}'; then
	//     log ERROR 'AdventureLog backend did not become available within 300 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for AdventureLog backend")
	if err := healthcheck.Until(30*time.Second, `{url: "${PUBLIC_SERVER_URL}"}`); err != nil {
		return fmt.Errorf("AdventureLog backend did not become available within 30 seconds")
	}

	// log INFO 'AdventureLog backend is available'
	logging.Info("AdventureLog backend is available")

	// exec '/usr/bin/node' 'start.js'
	logging.Info("Starting AdventureLog frontend")
	return process.Exec("/usr/bin/node", "start.js")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
