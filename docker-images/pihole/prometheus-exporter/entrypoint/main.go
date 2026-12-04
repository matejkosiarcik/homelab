package main

import (
	"context"
	"crypto/tls"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"

	"homelab/entrypointutils/httpcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Checking app availability'
	// if busybox timeout 90s busybox sh -c '
	//     set -euf
	//     insecure=""
	//     case "${SKIP_TLS_VERIFICATION-false}" in
	//     1 | [tT] | [tT][rR][uU][eE]) insecure="--insecure" ;;
	//     *) true ;;
	//     esac
	//     until curl --fail --silent --show-error --max-time 5 --output "/dev/null" ${insecure} "${PIHOLE_PROTOCOL}://${PIHOLE_HOSTNAME}:${PIHOLE_PORT}/api/info/login"; do
	//         busybox sleep 1
	//     done
	// '; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR "Timeout error: Pi-hole API did not become available on ${PIHOLE_HOSTNAME}:${PIHOLE_PORT}"
	//     exit "${timeout_status}"
	// fi
	logging.Info("Checking app availability")
	protocol, protocolSet := os.LookupEnv("PIHOLE_PROTOCOL")
	host, hostSet := os.LookupEnv("PIHOLE_HOSTNAME")
	port, portSet := os.LookupEnv("PIHOLE_PORT")
	if !protocolSet || !hostSet || !portSet {
		logging.Error("PIHOLE_PROTOCOL, PIHOLE_HOSTNAME, or PIHOLE_PORT is unset")
		return 1
	}
	skipTLS := strings.ToLower(os.Getenv("SKIP_TLS_VERIFICATION"))
	client := &http.Client{
		Timeout: 5 * time.Second,
		Transport: &http.Transport{
			Proxy:           http.ProxyFromEnvironment,
			TLSClientConfig: &tls.Config{InsecureSkipVerify: skipTLS == "1" || skipTLS == "t" || skipTLS == "true"},
		},
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
	defer client.CloseIdleConnections()
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	err := wait.Until(ctx, time.Second, func(ctx context.Context) error {
		request, err := http.NewRequestWithContext(ctx, http.MethodGet, protocol+"://"+host+":"+port+"/api/info/login", nil)
		if err == nil {
			err = httpcheck.Check(client, request)
		}
		if err != nil {
			fmt.Fprintln(os.Stderr, err)
		}
		return err
	})
	cancel()
	if err != nil {
		logging.Error("Timeout error: Pi-hole API did not become available on " + host + ":" + port)
		return 124
	}

	// log INFO 'App check successful'
	// log INFO 'Starting PiHole Prometheus exporter'
	// exec pihole-exporter "${@}"
	logging.Info("App check successful")
	logging.Info("Starting PiHole Prometheus exporter")
	if err := process.Exec("pihole-exporter", os.Args[1:]...); err != nil {
		logging.Error(err.Error())
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
