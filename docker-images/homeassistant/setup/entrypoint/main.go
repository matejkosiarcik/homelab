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
	client := httpcheck.NewClient(5*time.Second, false)
	client.Transport.(*http.Transport).Proxy = nil
	defer client.CloseIdleConnections()
	if err := wait.Until(ctx, 2*time.Second, func(ctx context.Context) error {
		request, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://app:8123", nil)
		if err != nil {
			return err
		}
		response, err := client.Do(request)
		if err != nil {
			return err
		}
		defer response.Body.Close()
		if response.StatusCode != http.StatusOK && response.StatusCode != http.StatusFound {
			return fmt.Errorf("unexpected HTTP status %d", response.StatusCode)
		}
		return nil
	}); err != nil {
		return fmt.Errorf("Home Assistant app did not become available within 60 seconds")
	}

	// log INFO 'Home Assistant app is ready'
	logging.Info("Home Assistant app is ready")

	// exec '/nodejs/bin/node' '/homelab/dist/main.js'
	logging.Info("Starting Home Assistant setup")
	return process.Exec("/nodejs/bin/node", "/homelab/dist/main.js")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
