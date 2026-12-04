package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	// check_volume_directory 'rw' '/homelab/tmpfs'
	if err := volume.CheckWritableDirectories("/homelab/logs/healthcheck", "/homelab/tmpfs"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// check_volume_file 'ro' '/homelab/tls-certs/server/server.crt'
	// check_volume_file 'ro' '/homelab/tls-certs/server/server.key'
	// check_volume_file 'ro' '/homelab/tls-certs/server/client-ca.crt'
	if err := volume.CheckReadOnlyFiles("/homelab/tls-certs/server/server.crt", "/homelab/tls-certs/server/server.key", "/homelab/tls-certs/server/client-ca.crt"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// STUNNEL_TIMEOUT_CLOSE="${STUNNEL_TIMEOUT_CLOSE:-900}"
	// export STUNNEL_TIMEOUT_CLOSE
	// case "${STUNNEL_TIMEOUT_CLOSE}" in
	// *[!0-9]*)
	//     log ERROR 'STUNNEL_TIMEOUT_CLOSE must be a number of seconds'
	//     exit 1
	//     ;;
	// esac
	timeout := os.Getenv("STUNNEL_TIMEOUT_CLOSE")
	if timeout == "" {
		timeout = "900"
	}
	if strings.Trim(timeout, "0123456789") != "" {
		logging.Error("STUNNEL_TIMEOUT_CLOSE must be a number of seconds")
		return 1
	}
	if err := os.Setenv("STUNNEL_TIMEOUT_CLOSE", timeout); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// config_in='/homelab/stunnel.conf'
	// config_out='/homelab/tmpfs/stunnel.conf'
	// envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
	input, output := "/homelab/stunnel.conf", "/homelab/tmpfs/stunnel.conf"
	if err := envsubst.RenderFile(input, output); err != nil {
		logging.Error(fmt.Sprintf("An error happened during processing of %s to %s: %v", input, output, err))
		return 1
	}

	// trap 'stop_children; exit 0' TERM INT
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer stop()
	var haproxy, stunnel *exec.Cmd
	var haproxyDone, stunnelDone chan error
	defer func() {
		// kill -TERM "${child_pid}" 2>'/dev/null' || true
		// wait "${child_pid}" 2>'/dev/null' || true
		for _, child := range []*exec.Cmd{haproxy, stunnel} {
			if child != nil && child.Process != nil {
				_ = child.Process.Signal(syscall.SIGTERM)
			}
		}
		for _, done := range []chan error{haproxyDone, stunnelDone} {
			if done != nil {
				<-done
			}
		}
	}()

	// '/docker-entrypoint.sh' &
	// haproxy_pid="${!}"
	haproxy = exec.Command("/docker-entrypoint.sh")
	haproxy.Stdout, haproxy.Stderr = os.Stdout, os.Stderr
	if err := haproxy.Start(); err != nil {
		logging.Error(err.Error())
		return 1
	}
	haproxyDone = make(chan error, 1)
	go func() { haproxyDone <- haproxy.Wait() }()

	// log INFO 'Waiting for the Docker API'
	// if ! busybox timeout 90s busybox sh -c '
	//     until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
	//         busybox sleep 1
	//     done
	// ' sh '{url: "http://127.0.0.1:2376/_ping", body: "OK"}'; then
	//     log ERROR 'Docker API did not become available'
	//     stop_children
	//     exit 1
	// fi
	logging.Info("Waiting for the Docker API")
	deadline, cancel := context.WithTimeout(ctx, 90*time.Second)
	err := wait.Until(deadline, time.Second, func(ctx context.Context) error {
		return healthcheck.Check(ctx, true, `{url: "http://127.0.0.1:2376/_ping", body: "OK"}`)
	})
	cancel()
	if ctx.Err() != nil {
		return 0
	}
	if err != nil {
		logging.Error("Docker API did not become available")
		return 1
	}

	// log INFO 'Docker API is available'
	logging.Info("Docker API is available")

	// stunnel "${config_out}" &
	// stunnel_pid="${!}"
	stunnel = exec.Command("stunnel", output)
	stunnel.Stdout, stunnel.Stderr = os.Stdout, os.Stderr
	if err := stunnel.Start(); err != nil {
		logging.Error(err.Error())
		return 1
	}
	stunnelDone = make(chan error, 1)
	go func() { stunnelDone <- stunnel.Wait() }()

	// wait "${haproxy_pid}" "${stunnel_pid}"
	status := 0
	for haproxyDone != nil || stunnelDone != nil {
		select {
		case <-ctx.Done():
			return 0
		case <-haproxyDone:
			haproxyDone = nil
		case err := <-stunnelDone:
			stunnelDone = nil
			status = process.ExitCode(err)
		}
	}
	return status
}

func main() {
	os.Exit(run())
}
