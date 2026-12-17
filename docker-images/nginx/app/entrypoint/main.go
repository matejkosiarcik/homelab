package main

import (
	"bufio"
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/base64"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"regexp"
	"strings"
	"syscall"
	"time"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

const (
	configPath = "/tmp/nginx/nginx.conf"
	certPath   = "/homelab/certs/letsencrypt/fullchain.pem"
	keyPath    = "/homelab/certs/letsencrypt/privkey.pem"
)

//	certificate_hash() {
//	    certificate_public_key="$(openssl x509 -in '/homelab/certs/letsencrypt/fullchain.pem' -pubkey -noout 2>/dev/null)" || return 1
//	    key_public_key="$(openssl pkey -in '/homelab/certs/letsencrypt/privkey.pem' -pubout 2>/dev/null)" || return 1
//	    [ "${certificate_public_key}" = "${key_public_key}" ] || return 1
//	    sha256sum '/homelab/certs/letsencrypt/fullchain.pem' '/homelab/certs/letsencrypt/privkey.pem'
//	}
func certificateHash() ([32]byte, error) {
	cert, err := os.ReadFile(certPath)
	if err != nil {
		return [32]byte{}, err
	}
	key, err := os.ReadFile(keyPath)
	if err != nil {
		return [32]byte{}, err
	}
	if _, err := tls.X509KeyPair(cert, key); err != nil {
		return [32]byte{}, err
	}
	hash := sha256.New()
	hash.Write(cert)
	hash.Write(key)
	var sum [32]byte
	copy(sum[:], hash.Sum(nil))
	return sum, nil
}

// inotifywait --monitor --event modify --event close_write --event create --event moved_to --format '%w%f' --include '(fullchain|privkey)\.pem$' '/homelab/certs/letsencrypt'
func startCertificateWatcher(ctx context.Context) (<-chan struct{}, <-chan error, error) {
	command := exec.CommandContext(ctx, "inotifywait", "--monitor", "--event", "modify", "--event", "close_write", "--event", "create", "--event", "moved_to", "--format", "%w%f", "--include", `(fullchain|privkey)\.pem$`, "/homelab/certs/letsencrypt")
	stdout, err := command.StdoutPipe()
	if err != nil {
		return nil, nil, err
	}
	stderr, err := command.StderrPipe()
	if err != nil {
		return nil, nil, err
	}
	if err := command.Start(); err != nil {
		return nil, nil, fmt.Errorf("start certificate watcher: %w", err)
	}

	events := make(chan struct{}, 1)
	done := make(chan error, 1)
	ready := make(chan struct{})
	go func() {
		scanner := bufio.NewScanner(stderr)
		for scanner.Scan() {
			line := scanner.Text()
			if line == "Watches established." {
				close(ready)
			} else if line != "Setting up watches." {
				logging.Error("inotifywait: " + line)
			}
		}
		if err := scanner.Err(); err != nil && ctx.Err() == nil {
			logging.Error(fmt.Sprintf("Could not read certificate watcher status: %v", err))
		}
	}()
	go func() {
		scanner := bufio.NewScanner(stdout)
		for scanner.Scan() {
			select {
			case events <- struct{}{}:
			default:
			}
		}
		scanErr := scanner.Err()
		waitErr := command.Wait()
		if scanErr != nil {
			done <- fmt.Errorf("read certificate watcher events: %w", scanErr)
		} else if waitErr != nil {
			done <- fmt.Errorf("certificate watcher exited: %w", waitErr)
		} else {
			done <- errors.New("certificate watcher exited unexpectedly")
		}
		close(done)
	}()
	select {
	case <-ready:
		// Check for a certificate change that happened before the watch was established
		select {
		case events <- struct{}{}:
		default:
		}
		return events, done, nil
	case err := <-done:
		return nil, nil, err
	}
}

var errCertificateTimeout = errors.New("nginx certificate and key did not become available")

func run() error {
	// check_volume_directory 'ro' '/homelab/certs/letsencrypt'
	if err := volume.CheckReadOnlyDirectory("/homelab/certs/letsencrypt"); err != nil {
		return err
	}

	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// check_volume_directory 'rw' '/homelab/run/nginx-status-socket'
	if err := volume.CheckWritableDirectory("/homelab/run/nginx-status-socket"); err != nil {
		return err
	}

	// Validate the credential before substituting it into the nginx config
	switch os.Getenv("HOMELAB_APP_TYPE") {
	case "prometheus", "smtp4dev", "vnc":
		encoded := os.Getenv("HOMELAB_UPSTREAM_BASIC_AUTH")
		decoded, err := base64.StdEncoding.DecodeString(encoded)
		if err != nil || base64.StdEncoding.EncodeToString(decoded) != encoded || !strings.HasPrefix(string(decoded), "admin:") || len(decoded) == len("admin:") {
			return errors.New("invalid HOMELAB_UPSTREAM_BASIC_AUTH")
		}
	}

	// host="${HOMELAB_APP_EXTERNAL_DOMAIN-}"
	// if ! printf '%s:' "${host}" | LC_ALL=C awk 'NR > 1 || $0 !~ /^[a-zA-Z0-9][a-zA-Z0-9.-]*:$/ { exit 1 } END { if (NR != 1) exit 1 }'; then
	//     log ERROR 'invalid HOMELAB_APP_EXTERNAL_DOMAIN'
	//     exit 1
	// fi
	// http_host="${host}"
	// case "${HOMELAB_ENV-}" in
	// prod) port='443' ;;
	// dev)
	//     port='8443'
	//     http_host="${host}:8080"
	//     host="${host}:8443"
	//     ;;
	// *)
	//     log ERROR 'invalid HOMELAB_ENV'
	//     exit 1
	//     ;;
	// esac
	// HOMELAB_NGINX_EXTERNAL_HOST="${host}"
	// HOMELAB_NGINX_HTTPS_PORT="${port}"
	// HOMELAB_NGINX_HTTP_EXTERNAL_HOST="${http_host}"
	// HOMELAB_NGINX_FORCE_HTTP='0'
	// if [ "${HOMELAB_FORCE_PROTOCOL-}" = 'HTTP' ]; then
	//     HOMELAB_NGINX_FORCE_HTTP='1'
	// fi
	// export HOMELAB_NGINX_EXTERNAL_HOST HOMELAB_NGINX_HTTPS_PORT HOMELAB_NGINX_HTTP_EXTERNAL_HOST HOMELAB_NGINX_FORCE_HTTP
	host := os.Getenv("HOMELAB_APP_EXTERNAL_DOMAIN")
	if !regexp.MustCompile(`^[a-zA-Z0-9][a-zA-Z0-9.-]*$`).MatchString(host) {
		return fmt.Errorf("invalid HOMELAB_APP_EXTERNAL_DOMAIN")
	}
	httpHost := host
	port := "443"
	switch os.Getenv("HOMELAB_ENV") {
	case "dev":
		port = "8443"
		httpHost += ":8080"
		host += ":8443"
	case "prod":
	default:
		return fmt.Errorf("invalid HOMELAB_ENV")
	}
	forceHTTP := "0"
	if os.Getenv("HOMELAB_FORCE_PROTOCOL") == "HTTP" {
		forceHTTP = "1"
	}
	for name, value := range map[string]string{
		"HOMELAB_NGINX_EXTERNAL_HOST":      host,
		"HOMELAB_NGINX_HTTP_EXTERNAL_HOST": httpHost,
		"HOMELAB_NGINX_HTTPS_PORT":         port,
		"HOMELAB_NGINX_FORCE_HTTP":         forceHTTP,
	} {
		if err := os.Setenv(name, value); err != nil {
			return err
		}
	}

	// log INFO 'Filling env placeholders in config'
	// config_in='/etc/nginx/nginx.conf'
	// config_out='/tmp/nginx/nginx.conf'
	// (umask 077; envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
	//     log ERROR "$(printf 'An error happened during processing of %s to %s' "${config_in}" "${config_out}")"
	//     exit 1
	// }; chmod 0600 "${config_out}")
	logging.Info("Filling env placeholders in config")
	input, output := "/etc/nginx/nginx.conf", configPath
	if err := envsubst.RenderFile(input, output); err != nil {
		return err
	}
	if err := os.Chmod(output, 0o600); err != nil {
		return err
	}

	// log INFO 'Waiting for certificates before starting'
	// if timeout 90s sh -c '
	//     set -euf
	//     until certificate_public_key="$(openssl x509 -in "/homelab/certs/letsencrypt/fullchain.pem" -pubkey -noout 2>/dev/null)" &&
	//         key_public_key="$(openssl pkey -in "/homelab/certs/letsencrypt/privkey.pem" -pubout 2>/dev/null)" &&
	//         [ "${certificate_public_key}" = "${key_public_key}" ] &&
	//         sha256sum "/homelab/certs/letsencrypt/fullchain.pem" "/homelab/certs/letsencrypt/privkey.pem" >/dev/null 2>&1; do
	//         sleep 1
	//     done
	// '; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR 'Timeout error: nginx certificate and key did not become available'
	//     exit "${timeout_status}"
	// fi
	// last_hash="$(certificate_hash)"
	logging.Info("Waiting for certificates before starting")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	err := wait.Until(ctx, time.Second, func(context.Context) error {
		_, err := certificateHash()
		return err
	})
	cancel()
	if err != nil {
		return fmt.Errorf("%w: %v", errCertificateTimeout, err)
	}
	lastHash, err := certificateHash()
	if err != nil {
		return err
	}

	// log INFO 'Validating nginx config'
	// nginx -t -c '/tmp/nginx/nginx.conf'
	// log INFO 'Nginx config valid'
	logging.Info("Validating nginx config")
	if err := process.Run("nginx", "-t", "-c", configPath); err != nil {
		return fmt.Errorf("nginx config is not valid: %w", err)
	}
	logging.Info("Nginx config valid")

	// inotifywait --monitor --event modify --event close_write --event create --event moved_to --format '%w%f' --include '(fullchain|privkey)\.pem$' '/homelab/certs/letsencrypt' >"${events_fifo}" 2>"${watcher_status}" &
	watchContext, stopWatch := context.WithCancel(context.Background())
	events, watcherDone, err := startCertificateWatcher(watchContext)
	if err != nil {
		stopWatch()
		return err
	}
	defer func() {
		stopWatch()
		<-watcherDone
	}()

	// log INFO 'Starting nginx'
	// nginx -c '/tmp/nginx/nginx.conf' -g 'daemon off;' &
	// nginx_pid="${!}"
	logging.Info("Starting nginx")
	child, done, err := process.Start("nginx", "-c", configPath, "-g", "daemon off;")
	if err != nil {
		return err
	}
	nginxStopped := false
	defer func() {
		if !nginxStopped {
			_ = child.Process.Signal(syscall.SIGQUIT)
			<-done
		}
	}()

	// trap cleanup EXIT
	// trap stop_nginx TERM INT
	// wait "${nginx_pid}"
	termination := make(chan os.Signal, 1)
	signal.Notify(termination, syscall.SIGTERM, syscall.SIGINT)
	defer signal.Stop(termination)
	timer := time.NewTimer(time.Hour)
	if !timer.Stop() {
		<-timer.C
	}
	defer timer.Stop()
	var reload <-chan time.Time
	scheduleReload := func(delay time.Duration) {
		if !timer.Stop() && reload != nil {
			select {
			case <-timer.C:
			default:
			}
		}
		timer.Reset(delay)
		reload = timer.C
	}
	for {
		select {
		case <-termination:
			if err := child.Process.Signal(syscall.SIGQUIT); err != nil {
				return err
			}
			err := <-done
			nginxStopped = true
			return err
		case err := <-done:
			nginxStopped = true
			return err
		case err := <-watcherDone:
			return err
		case <-events:
			// sleep 1
			scheduleReload(time.Second)
		case <-reload:
			reload = nil
			// current_hash="$(certificate_hash)"
			// nginx -t -c '/tmp/nginx/nginx.conf'
			// kill -HUP "${nginx_pid}"
			sum, err := certificateHash()
			if err != nil {
				scheduleReload(5 * time.Second)
				continue
			}
			if sum == lastHash {
				continue
			}
			if err := process.Run("nginx", "-t", "-c", configPath); err != nil {
				logging.Error(fmt.Sprintf("Certificate reload validation failed: %v", err))
				scheduleReload(5 * time.Second)
				continue
			}
			if err := child.Process.Signal(syscall.SIGHUP); err != nil {
				logging.Error(fmt.Sprintf("Certificate reload failed: %v", err))
				scheduleReload(5 * time.Second)
				continue
			}
			lastHash = sum
			logging.Info("Reloaded nginx after certificate change")
		}
	}
}

func main() {
	if err := run(); err != nil {
		if errors.Is(err, errCertificateTimeout) {
			logging.Error("Timeout error: " + errCertificateTimeout.Error())
			os.Exit(124)
		}
		logging.Error(err.Error())
		os.Exit(1)
	}
}
