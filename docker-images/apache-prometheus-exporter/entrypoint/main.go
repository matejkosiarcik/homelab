package main

import (
	"context"
	"crypto/tls"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"syscall"
	"time"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		return 1
	}

	// trap 'exit 0' TERM
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM)
	defer stop()

	// apache_host='apache'
	// if [ "${HOMELAB_CONTAINER_VARIANT-}" != '' ] && [ "${HOMELAB_CONTAINER_VARIANT}" != 'default' ]; then
	//     apache_host="${apache_host}-${HOMELAB_CONTAINER_VARIANT}"
	// fi
	host := "apache"
	if variant := os.Getenv("HOMELAB_CONTAINER_VARIANT"); variant != "" && variant != "default" {
		host += "-" + variant
	}

	// APACHE_STATUS_HOST="${apache_host}"
	// export APACHE_STATUS_HOST
	if err := os.Setenv("APACHE_STATUS_HOST", host); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Checking Apache status endpoint availability'
	logging.Info("Checking Apache status endpoint availability")

	// if busybox timeout 90s busybox sh -c '
	//     set -euf
	//     until curl --fail --silent --show-error --insecure --max-time 5 --user "status:${PROXY_STATUS_PASSWORD}" --output "/dev/null" "https://${APACHE_STATUS_HOST}/.apache/status?auto"; do
	//         busybox sleep 1
	//     done
	// '; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR 'Timeout error: Apache status endpoint did not become available'
	//     exit "${timeout_status}"
	// fi
	password, ok := os.LookupEnv("PROXY_STATUS_PASSWORD")
	if !ok {
		logging.Error("Timeout error: Apache status endpoint did not become available")
		return 1
	}
	deadline, cancel := context.WithTimeout(ctx, 90*time.Second)
	client := &http.Client{
		Timeout: 5 * time.Second,
		Transport: &http.Transport{
			Proxy:           http.ProxyFromEnvironment,
			TLSClientConfig: &tls.Config{InsecureSkipVerify: true},
		},
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
	defer client.CloseIdleConnections()
	err := wait.Until(deadline, time.Second, func(ctx context.Context) error {
		err := checkApacheStatus(ctx, client, host, password)
		if err != nil {
			fmt.Fprintln(os.Stderr, err)
		}
		return err
	})
	cancel()
	if ctx.Err() != nil {
		return 0
	}
	if err != nil {
		logging.Error("Timeout error: Apache status endpoint did not become available")
		return 124
	}

	// log INFO 'Apache status endpoint is available'
	logging.Info("Apache status endpoint is available")

	// log INFO 'Starting Apache Prometheus exporter'
	// prometheus-apache-exporter --insecure --scrape_uri="https://status:${PROXY_STATUS_PASSWORD}@${apache_host}/.apache/status?auto" &
	// program_pid="${!}"
	// wait "${program_pid}"
	logging.Info("Starting Apache Prometheus exporter")
	command := exec.Command("prometheus-apache-exporter", "--insecure", "--scrape_uri=https://status:"+password+"@"+host+"/.apache/status?auto")
	command.Stdout, command.Stderr = os.Stdout, os.Stderr
	if err := command.Start(); err != nil {
		logging.Error(err.Error())
		return 1
	}

	done := make(chan error, 1)
	go func() { done <- command.Wait() }()
	select {
	case <-ctx.Done():
		return 0
	case err := <-done:
		return process.ExitCode(err)
	}
}

func checkApacheStatus(ctx context.Context, client *http.Client, host, password string) error {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, "https://"+host+"/.apache/status?auto", nil)
	if err != nil {
		return err
	}
	request.SetBasicAuth("status", password)
	response, err := client.Do(request)
	if err != nil {
		return err
	}
	defer response.Body.Close()
	if response.StatusCode >= 400 {
		return fmt.Errorf("Apache status endpoint returned HTTP %d", response.StatusCode)
	}
	_, err = io.Copy(io.Discard, response.Body)
	return err
}

func main() {
	os.Exit(run())
}
