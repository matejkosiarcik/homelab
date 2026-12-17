package main

import (
	"context"
	"encoding/base64"
	"fmt"
	"io/fs"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"homelab/entrypointutils/fswatch"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func prepareVolumes() error {
	// check_volume_directory 'ro' '/homelab/certs/letsencrypt'
	if err := volume.CheckReadOnlyDirectory("/homelab/certs/letsencrypt"); err != nil {
		return err
	}

	// check_volume_directory 'rw' '/homelab/logs/apache'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/homelab/logs/apache", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// if [ "$(find '/homelab/users' -type f | wc -l)" -lt '1' ]; then
	//     log ERROR 'No user files found in /homelab/users'
	//     exit 1
	// fi
	// if ! failed_file="$(find '/homelab/users' -type f ! -exec sh -c '
	//     set -euf
	//     . "/homelab/check-volume.sh"
	//     check_volume_file "ro" "${1}"
	// ' sh {} \; -print -quit)"; then
	//     log ERROR 'Error: Could not inspect user files'
	//     exit 1
	// fi
	// if [ -n "${failed_file}" ]; then
	//     log ERROR 'Error: Failure during file inspection'
	//     exit 1
	// fi
	count := 0
	err := filepath.WalkDir("/homelab/users", func(path string, entry fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if !entry.Type().IsRegular() {
			return nil
		}
		count++
		return volume.CheckReadOnlyFile(path)
	})
	if err != nil {
		return fmt.Errorf("could not inspect user files: %w", err)
	}
	if count == 0 {
		return fmt.Errorf("No user files found in /homelab/users")
	}

	// mkdir -p '/homelab/logs/apache'
	// touch '/homelab/logs/apache/generic-access.log' '/homelab/logs/apache/generic-error.log' '/homelab/logs/apache/http-access.log' '/homelab/logs/apache/http-error.log' '/homelab/logs/apache/https-access.log' '/homelab/logs/apache/https-error.log'
	for _, name := range []string{"generic-access.log", "generic-error.log", "http-access.log", "http-error.log", "https-access.log", "https-error.log"} {
		path := filepath.Join("/homelab/logs/apache", name)
		file, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY, 0o666)
		if err != nil {
			return err
		}
		if err := file.Close(); err != nil {
			return err
		}
		now := time.Now()
		if err := os.Chtimes(path, now, now); err != nil {
			return err
		}
	}

	return nil
}

func configureEnvironment() error {
	// if [ "${HOMELAB_ENV-x}" = 'x' ]; then
	// if [ "${HOMELAB_APP_TYPE-x}" = 'x' ]; then
	// if [ "${HOMELAB_APP_EXTERNAL_DOMAIN-x}" = 'x' ]; then
	for _, name := range []string{"HOMELAB_ENV", "HOMELAB_APP_TYPE", "HOMELAB_APP_EXTERNAL_DOMAIN"} {
		value, ok := os.LookupEnv(name)
		if !ok || value == "x" {
			return fmt.Errorf("%s unset", name)
		}
	}
	switch os.Getenv("HOMELAB_APP_TYPE") {
	case "prometheus", "smtp4dev", "vnc":
		encoded := os.Getenv("HOMELAB_UPSTREAM_BASIC_AUTH")
		decoded, err := base64.StdEncoding.DecodeString(encoded)
		if err != nil || !strings.HasPrefix(string(decoded), "admin:") || len(decoded) == len("admin:") {
			return fmt.Errorf("invalid HOMELAB_UPSTREAM_BASIC_AUTH")
		}
	}

	// if [ "${HOMELAB_ENV}" = 'prod' ]; then
	//     PROXY_HTTP_PORT='80'
	// elif [ "${HOMELAB_ENV}" = 'dev' ]; then
	//     PROXY_HTTP_PORT='8080'
	// if [ "${HOMELAB_ENV}" = 'prod' ]; then
	//     PROXY_HTTPS_PORT='443'
	// elif [ "${HOMELAB_ENV}" = 'dev' ]; then
	//     PROXY_HTTPS_PORT='8443'
	httpPort, httpsPort := "80", "443"
	switch os.Getenv("HOMELAB_ENV") {
	case "prod":
	case "dev":
		httpPort, httpsPort = "8080", "8443"
	default:
		return fmt.Errorf("Unknown HOMELAB_ENV: %s for HOMELAB_APP_TYPE: %s", os.Getenv("HOMELAB_ENV"), os.Getenv("HOMELAB_APP_TYPE"))
	}

	// if [ "${PROXY_HTTPS_PORT}" = '443' ]; then
	//     PROXY_EXTERNAL_HOST="${HOMELAB_APP_EXTERNAL_DOMAIN}"
	// else
	//     PROXY_EXTERNAL_HOST="${HOMELAB_APP_EXTERNAL_DOMAIN}:${PROXY_HTTPS_PORT}"
	// fi
	host := os.Getenv("HOMELAB_APP_EXTERNAL_DOMAIN")
	if httpsPort != "443" {
		host += ":" + httpsPort
	}

	// if [ "${HOMELAB_FORCE_PROTOCOL-}" = 'HTTP' ]; then
	//     PROXY_FORCE_HTTPS='false'
	// else
	//     PROXY_FORCE_HTTPS='true'
	// if [ "${HOMELAB_FORCE_PROTOCOL-}" = 'HTTP' ]; then
	//     PROXY_REDIRECT_TO_HTTP_OR_HTTPS='HTTP'
	// elif [ "${HOMELAB_FORCE_PROTOCOL-}" = 'HTTPS' ] || [ "${PROXY_FORCE_HTTPS}" = 'true' ]; then
	//     PROXY_REDIRECT_TO_HTTP_OR_HTTPS='HTTPS'
	forceHTTPS, redirect := "true", "HTTPS"
	if os.Getenv("HOMELAB_FORCE_PROTOCOL") == "HTTP" {
		forceHTTPS, redirect = "false", "HTTP"
	}

	// export datetime_format
	// export PROXY_HTTP_PORT
	// export PROXY_HTTPS_PORT
	// export PROXY_EXTERNAL_HOST
	// export PROXY_FORCE_HTTPS
	// export PROXY_REDIRECT_TO_HTTP_OR_HTTPS
	// PROXY_PROMETHEUS_EXPORTER_URL='http://apache-prometheus-exporter:9117'
	// export PROXY_PROMETHEUS_EXPORTER_URL
	for name, value := range map[string]string{
		"datetime_format":                 "+%Y-%m-%dT%H:%M:%S.%3NZ",
		"PROXY_HTTP_PORT":                 httpPort,
		"PROXY_HTTPS_PORT":                httpsPort,
		"PROXY_EXTERNAL_HOST":             host,
		"PROXY_FORCE_HTTPS":               forceHTTPS,
		"PROXY_REDIRECT_TO_HTTP_OR_HTTPS": redirect,
		"PROXY_PROMETHEUS_EXPORTER_URL":   "http://apache-prometheus-exporter:9117",
	} {
		if err := os.Setenv(name, value); err != nil {
			return err
		}
	}

	return nil
}

func watchCertificates(ctx context.Context) {
	// inotifywait --monitor --event modify --format '%w%f' --include 'fullchain\.pem' '/homelab/certs/letsencrypt' | while IFS= read -r _; do
	//     sleep 1
	//     log INFO 'Detected new certificates - Restarting apache'
	//     apachectl -k restart
	// done &
	watcher, err := fswatch.New("/homelab/certs/letsencrypt", fswatch.Modify, false)
	if err != nil {
		logging.Error(err.Error())
		return
	}
	go func() {
		defer watcher.Close()
		done := make(chan struct{})
		defer close(done)
		go func() {
			select {
			case <-ctx.Done():
				_ = watcher.Close()
			case <-done:
			}
		}()
		err := watcher.Watch(func(path string, _ fswatch.Events) error {
			if strings.Contains(path, "fullchain.pem") {
				time.Sleep(time.Second)
				logging.Info("Detected new certificates - Restarting apache")
				restart := exec.CommandContext(ctx, "apachectl", "-k", "restart")
				restart.Stdout, restart.Stderr = os.Stdout, os.Stderr
				_ = restart.Run()
			}
			return nil
		})
		if err != nil && ctx.Err() == nil {
			logging.Error(err.Error())
		}
	}()
}

func run() int {
	if err := prepareVolumes(); err != nil {
		logging.Error(err.Error())
		return 1
	}

	if err := configureEnvironment(); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Waiting for certificates before starting'
	// if timeout 90s sh -c '
	//     set -euf
	//     until [ -e "/homelab/certs/letsencrypt/fullchain.pem" ]; do
	//         sleep 1
	//     done
	// '; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR 'Timeout error: Apache certificate did not become available'
	//     exit "${timeout_status}"
	// fi
	logging.Info("Waiting for certificates before starting")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	err := wait.Until(ctx, time.Second, func(context.Context) error {
		_, err := os.Stat("/homelab/certs/letsencrypt/fullchain.pem")
		return err
	})
	cancel()
	if err != nil {
		logging.Error("Timeout error: Apache certificate did not become available")
		return 124
	}

	// log INFO 'Certificates are available'
	// sleep 1
	logging.Info("Certificates are available")
	time.Sleep(time.Second)

	// inotifywait --monitor --event modify --format '%w%f' --include 'fullchain\.pem' '/homelab/certs/letsencrypt' | while IFS= read -r _; do
	watchContext, stopWatch := context.WithCancel(context.Background())
	defer stopWatch()
	watchCertificates(watchContext)

	// trap 'apachectl -k stop; exit 0' TERM
	termination := make(chan os.Signal, 1)
	signal.Notify(termination, syscall.SIGTERM)
	defer signal.Stop(termination)

	// log INFO 'Starting Apache'
	// apachectl -D FOREGROUND &
	// apache_pid="${!}"
	// wait "${apache_pid}"
	logging.Info("Starting Apache")
	_, done, err := process.Start("apachectl", "-D", "FOREGROUND")
	if err != nil {
		logging.Error(err.Error())
		return 1
	}

	select {
	case <-termination:
		stop := exec.Command("apachectl", "-k", "stop")
		stop.Stdout, stop.Stderr = os.Stdout, os.Stderr
		_ = stop.Run()
		return 0
	case err := <-done:
		return process.ExitCode(err)
	}
}

func main() {
	os.Exit(run())
}
