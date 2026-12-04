package process

import (
	"errors"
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

// ExitCode returns a shell-compatible status for a completed child process
func ExitCode(err error) int {
	if err == nil {
		return 0
	}
	var exitError *exec.ExitError
	if errors.As(err, &exitError) {
		if status, ok := exitError.Sys().(syscall.WaitStatus); ok && status.Signaled() {
			return 128 + int(status.Signal())
		}
		if code := exitError.ExitCode(); code >= 0 {
			return code
		}
	}
	return 1
}
