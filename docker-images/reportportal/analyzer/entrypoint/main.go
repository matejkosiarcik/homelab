package main

import (
	"context"
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// log INFO 'Waiting for OpenSearch'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}'; then
	//     log ERROR 'OpenSearch did not become available within 90 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for OpenSearch")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	endpoint := `{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}`
	if err := healthcheck.Until(ctx, time.Second, true, endpoint); err != nil {
		return fmt.Errorf("OpenSearch did not become available within 90 seconds")
	}

	// log INFO 'OpenSearch is available'
	logging.Info("OpenSearch is available")

	// exec '/venv/bin/python' 'app/main.py'
	return process.Exec("/venv/bin/python", "app/main.py")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
