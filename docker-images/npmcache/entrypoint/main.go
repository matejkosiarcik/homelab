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
	// log INFO 'Waiting for Redis'
	// if ! busybox timeout 90s busybox sh -c '
	//     until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
	//         busybox sleep 1
	//     done
	// ' sh '{url: "redis://redis", password: "${REDIS_PASSWORD}"}'; then
	//     log ERROR 'Redis did not become available'
	//     exit 1
	// fi
	logging.Info("Waiting for Redis")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := healthcheck.Until(ctx, time.Second, true, `{url: "redis://redis", password: "${REDIS_PASSWORD}"}`); err != nil {
		return fmt.Errorf("Redis did not become available")
	}

	// log INFO 'Redis is available'
	logging.Info("Redis is available")

	// exec ncp --listen 0.0.0.0:8080 --redis-address 'redis:6379' --redis-password "${REDIS_PASSWORD}"
	password, ok := os.LookupEnv("REDIS_PASSWORD")
	if !ok {
		return fmt.Errorf("REDIS_PASSWORD is unset")
	}
	return process.Exec("ncp", "--listen", "0.0.0.0:8080", "--redis-address", "redis:6379", "--redis-password", password)
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
