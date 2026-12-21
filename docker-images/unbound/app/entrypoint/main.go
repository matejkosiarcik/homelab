package main

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"

	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

const (
	socketDirectory = "/homelab/sock"
	configFile      = "/homelab/unbound.conf"
)

func createAndTouchFile(path string, mode os.FileMode) error {
	file, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, mode)
	if err != nil {
		return err
	}
	if err := file.Close(); err != nil {
		return err
	}
	now := time.Now()
	return os.Chtimes(path, now, now)
}

func touchSocket(path string) error {
	now := time.Now()
	err := os.Chtimes(path, now, now)
	if errors.Is(err, os.ErrNotExist) {
		err = createAndTouchFile(path, 0o666)
	}
	if err != nil {
		return fmt.Errorf("touch %s: %w", path, err)
	}
	return nil
}

func touchLogIfMissing(path string) error {
	const mode = 0o644
	if _, err := os.Stat(path); err == nil {
		return nil
	}
	if err := createAndTouchFile(path, mode); err != nil {
		return err
	}
	return os.Chmod(path, mode)
}

func run() error {
	// check_volume_directory 'rw' '/homelab/sock'
	// check_volume_directory 'rw' '/homelab/logs/default'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories(socketDirectory, "/homelab/logs/default", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// ls -lah '/homelab/sock' >'/dev/null' # This command has to be here, it seem to help with issue `touch: cannot touch '<file>': Operation not supported`
	entries, err := os.ReadDir(socketDirectory)
	if err != nil {
		return err
	}
	for _, entry := range entries {
		if _, err := os.Lstat(filepath.Join(socketDirectory, entry.Name())); err != nil {
			return err
		}
	}

	// touch '/homelab/sock/unbound.sock'
	if err := touchSocket("/homelab/sock/unbound.sock"); err != nil {
		return err
	}

	// if [ ! -e '/homelab/logs/default/unbound.log' ]; then
	//     touch '/homelab/logs/default/unbound.log'
	//     chmod 0644 '/homelab/logs/default/unbound.log'
	// fi
	if err := touchLogIfMissing("/homelab/logs/default/unbound.log"); err != nil {
		return err
	}

	// log INFO 'Checking config'
	// unbound-checkconf '/homelab/unbound.conf'
	// log INFO 'Config OK'
	logging.Info("Checking config")
	if err := process.Run("unbound-checkconf", configFile); err != nil {
		return err
	}
	logging.Info("Config OK")

	// log INFO 'Starting unbound'
	// exec unbound -v -d -c '/homelab/unbound.conf'
	logging.Info("Starting unbound")
	return process.Exec("unbound", "-v", "-d", "-c", configFile)
}

func main() {
	entrypoint.MainWithExitCode(run)
}
