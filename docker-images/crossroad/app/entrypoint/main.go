package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/default/logs'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories(
		"/homelab/logs/default/logs",
		"/homelab/logs/healthcheck",
	); err != nil {
		return err
	}

	// mkdir -p '/app/.next/server/pages'
	// cp -R '/homelab/original/app/.next/server/pages/.' '/app/.next/server/pages'
	// mkdir -p '/app/config'
	// cp -R '/homelab/config/.' '/app/config'
	for _, directory := range []struct{ source, destination string }{
		{"/homelab/original/app/.next/server/pages", "/app/.next/server/pages"},
		{"/homelab/config", "/app/config"},
	} {
		if err := files.CopyDirectoryContents(directory.source, directory.destination); err != nil {
			return err
		}
	}

	// exec '/usr/local/bin/docker-entrypoint.sh' node 'server.js'
	logging.Info("Starting Crossroad")
	return process.Exec("/usr/local/bin/docker-entrypoint.sh", "node", "server.js")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}
