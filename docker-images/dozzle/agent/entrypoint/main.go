package main

import (
	"context"
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/wait"
)

func run() error {
	// log INFO 'Checking Docker API availability'
	// if ! busybox timeout 90 busybox sh -c '
	//     until healthcheck --endpoint "{url: '\''https://docker-sockguard:2375/containers/json'\'', tlsServerCACert: '\''/homelab/tls-certs/client/docker-sockguard/ca.pem'\'', tlsClientCert: '\''/homelab/tls-certs/client/docker-sockguard/cert.pem'\'', tlsClientKey: '\''/homelab/tls-certs/client/docker-sockguard/key.pem'\''}"; do
	//         busybox sleep 1
	//     done
	// '; then
	//     log ERROR 'Docker API did not become available through SockGuard'
	//     exit 1
	// fi
	logging.Info("Checking Docker API availability")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	endpoint := `{url: 'https://docker-sockguard:2375/containers/json', tlsServerCACert: '/homelab/tls-certs/client/docker-sockguard/ca.pem', tlsClientCert: '/homelab/tls-certs/client/docker-sockguard/cert.pem', tlsClientKey: '/homelab/tls-certs/client/docker-sockguard/key.pem'}`
	if err := wait.Until(ctx, time.Second, func(ctx context.Context) error {
		return healthcheck.Check(ctx, false, endpoint)
	}); err != nil {
		return fmt.Errorf("Docker API did not become available through SockGuard")
	}

	// log INFO 'Docker API is available'
	logging.Info("Docker API is available")

	// exec dozzle agent "${@}"
	return process.Exec("dozzle", append([]string{"agent"}, os.Args[1:]...)...)
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
