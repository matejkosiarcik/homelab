package main

import (
	"context"
	"fmt"
	"net/http"
	"os"
	"time"

	"homelab/entrypointutils/httpcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/wait"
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
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	client := httpcheck.NewClient(5*time.Second, false)
	client.CheckRedirect = nil
	client.Transport.(*http.Transport).Proxy = nil
	defer client.CloseIdleConnections()
	if err := wait.Until(ctx, time.Second, func(ctx context.Context) error {
		request, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://app:8000/api/v3/status", nil)
		if err != nil {
			return err
		}
		response, err := client.Do(request)
		if err != nil {
			return err
		}
		defer response.Body.Close()
		if response.StatusCode != http.StatusOK && response.StatusCode != http.StatusBadRequest {
			return fmt.Errorf("unexpected HTTP status %d", response.StatusCode)
		}
		return nil
	}); err != nil {
		return fmt.Errorf("Healthchecks app did not become available within 60 seconds")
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
