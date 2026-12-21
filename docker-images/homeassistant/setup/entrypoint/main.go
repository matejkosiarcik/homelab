package main

import (
	"context"
	"fmt"
	"time"

	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// log INFO 'Waiting for the Home Assistant app'
	// if ! timeout 60s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 2
	//     done
	// ' sh "{url: 'http://app:8123', noRedirect: true, status: '200,302'}"; then
	//     log ERROR 'Home Assistant app did not become available within 60 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for the Home Assistant app")
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	endpoint := `{url: 'http://app:8123', noRedirect: true, status: '200,302'}`
	if err := wait.Until(ctx, 2*time.Second, func(ctx context.Context) error {
		return healthcheck.Check(ctx, endpoint)
	}); err != nil {
		return fmt.Errorf("Home Assistant app did not become available within 60 seconds: %w", err)
	}

	// log INFO 'Home Assistant app is ready'
	logging.Info("Home Assistant app is ready")

	// exec '/nodejs/bin/node' '/homelab/dist/main.js'
	logging.Info("Starting Home Assistant setup")
	return process.Exec("/nodejs/bin/node", "/homelab/dist/main.js")
}

func main() {
	entrypoint.Main(run)
}
