package status

import (
	"fmt"

	"homelab/entrypointutils/files"
)

// File is the status file read by the container healthcheck
const File = "/homelab/tmpfs/status.txt"

// Starting marks the container as still starting
func Starting() error {
	return write("starting\n")
}

// Started marks the container as started
func Started() error {
	return write("started\n")
}

func write(status string) error {
	if err := files.WriteFileWithMode(File, []byte(status), 0o644); err != nil {
		return fmt.Errorf("write status file %s: %w", File, err)
	}
	return nil
}
