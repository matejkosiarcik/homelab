package process

import (
	"fmt"
	"os"
	"os/exec"
	"syscall"
)

// Exec replaces the current process with the requested command
func Exec(command string, args ...string) error {
	path, err := exec.LookPath(command)
	if err != nil {
		return fmt.Errorf("find executable %s: %w", command, err)
	}
	argv := append([]string{command}, args...)
	if err := syscall.Exec(path, argv, os.Environ()); err != nil {
		return fmt.Errorf("execute %s: %w", command, err)
	}
	return nil
}
