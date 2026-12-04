package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	for _, path := range []string{
		"/homelab/logs/default/logs",
		"/homelab/logs/healthcheck",
	} {
		if err := volume.CheckWritableDirectory(path); err != nil {
			return err
		}
	}

	for _, directory := range []struct{ source, destination string }{
		{"/homelab/original/app/.next/server/pages", "/app/.next/server/pages"},
		{"/homelab/config", "/app/config"},
	} {
		if err := files.CopyDirectoryContents(directory.source, directory.destination); err != nil {
			return err
		}
	}

	return process.Exec("/usr/local/bin/docker-entrypoint.sh", "node", "server.js")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}
