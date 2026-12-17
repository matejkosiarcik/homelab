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
	// log INFO 'Checking Docker API availability'
	// if ! timeout 90 sh -c '
	//     until healthcheck --endpoint "{url: '\''https://docker-sockguard:2375/containers/json'\'', tlsServerCACert: '\''/homelab/tls-certs/client/docker-sockguard/ca.pem'\'', tlsClientCert: '\''/homelab/tls-certs/client/docker-sockguard/cert.pem'\'', tlsClientKey: '\''/homelab/tls-certs/client/docker-sockguard/key.pem'\''}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// '; then
	//     log ERROR 'Docker API did not become available through SockGuard'
	//     exit 1
	// fi
	logging.Info("Checking Docker API availability")
	endpoint := `{url: 'https://docker-sockguard:2375/containers/json', tlsServerCACert: '/homelab/tls-certs/client/docker-sockguard/ca.pem', tlsClientCert: '/homelab/tls-certs/client/docker-sockguard/cert.pem', tlsClientKey: '/homelab/tls-certs/client/docker-sockguard/key.pem'}`
	if err := healthcheck.Until(90*time.Second, endpoint); err != nil {
		return fmt.Errorf("Docker API did not become available through SockGuard")
	}

	// log INFO 'Docker API is available'
	logging.Info("Docker API is available")

	// exec dozzle agent
	logging.Info("Starting Dozzle Agent")
	return process.Exec("dozzle", "agent")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
