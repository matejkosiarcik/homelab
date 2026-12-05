package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"time"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func touchIfMissing(path string, mode os.FileMode, chmod bool) error {
	if _, err := os.Stat(path); err == nil {
		return nil
	}
	file, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, mode)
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
	if chmod {
		return os.Chmod(path, mode)
	}
	return nil
}

func run() error {
	// check_volume_directory 'rw' '/homelab/sock'
	// check_volume_directory 'rw' '/homelab/logs/default'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/homelab/sock", "/homelab/logs/default", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// busybox ls -lah '/homelab/sock' >'/dev/null' # This command has to be here, it seem to help with issue `touch: cannot touch '<file>': Operation not supported`
	entries, err := os.ReadDir("/homelab/sock")
	if err != nil {
		return err
	}
	for _, entry := range entries {
		if _, err := os.Lstat(filepath.Join("/homelab/sock", entry.Name())); err != nil {
			return err
		}
	}

	// if [ ! -e '/homelab/sock/unbound.sock' ]; then
	//     busybox touch '/homelab/sock/unbound.sock'
	// fi
	if err := touchIfMissing("/homelab/sock/unbound.sock", 0o666, false); err != nil {
		return err
	}

	// if [ ! -e '/homelab/logs/default/unbound.log' ]; then
	//     busybox touch '/homelab/logs/default/unbound.log'
	//     busybox chmod 0644 '/homelab/logs/default/unbound.log'
	// fi
	if err := touchIfMissing("/homelab/logs/default/unbound.log", 0o644, true); err != nil {
		return err
	}

	// log INFO 'Checking config'
	// unbound-checkconf '/homelab/unbound.conf'
	// log INFO 'Config OK'
	logging.Info("Checking config")
	check := exec.Command("unbound-checkconf", "/homelab/unbound.conf")
	check.Stdin, check.Stdout, check.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := check.Run(); err != nil {
		return err
	}
	logging.Info("Config OK")

	// log INFO 'Starting unbound'
	// exec unbound -v -d -c '/homelab/unbound.conf'
	logging.Info("Starting unbound")
	return process.Exec("unbound", "-v", "-d", "-c", "/homelab/unbound.conf")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
