package main

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"time"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

var errFoundRRD = errors.New("found RRD file")

func checkRRDFile(ctx context.Context) error {
	err := filepath.WalkDir("/homelab/data", func(path string, entry fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if ctxErr := ctx.Err(); ctxErr != nil {
			return ctxErr
		}
		if entry.Type().IsRegular() && filepath.Ext(path) == ".rrd" {
			return errFoundRRD
		}
		return nil
	})
	if errors.Is(err, errFoundRRD) {
		return nil
	}
	if err != nil {
		return err
	}
	return fmt.Errorf("no RRD file found")
}

func run() error {
	// check_volume_directory 'ro' '/homelab/data'
	if err := volume.CheckReadOnlyDirectory("/homelab/data"); err != nil {
		return err
	}

	// check_volume_directory 'rw' '/homelab/cache'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	// check_volume_directory 'rw' '/homelab/tmpfs'
	if err := volume.CheckWritableDirectories("/homelab/cache", "/homelab/logs/healthcheck", "/homelab/tmpfs"); err != nil {
		return err
	}

	// mkdir -m 0700 '/homelab/tmpfs/dynamic'
	if err := os.Mkdir("/homelab/tmpfs/dynamic", 0o700); err != nil {
		return fmt.Errorf("create dynamic directory: %w", err)
	}

	// log INFO 'Waiting for SmokePing backend'
	// if ! timeout 30s sh -c '
	//     until find "/homelab/data" -type f -name "*.rrd" | grep --quiet .; do
	//         sleep 1
	//     done
	// '; then
	//     log ERROR 'SmokePing backend did not become available within 30 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for SmokePing backend")
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if err := wait.Until(ctx, time.Second, checkRRDFile); err != nil {
		return fmt.Errorf("SmokePing backend did not become available within 30 seconds")
	}

	// log INFO 'SmokePing backend is available'
	logging.Info("SmokePing backend is available")

	// log INFO 'Starting Lighttpd'
	logging.Info("Starting Lighttpd")

	// exec lighttpd -D -f '/etc/lighttpd/lighttpd.conf'
	return process.Exec("lighttpd", "-D", "-f", "/etc/lighttpd/lighttpd.conf")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
