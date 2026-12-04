package process

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"syscall"
)

// Start runs a child with inherited output and reports its completion on a channel
func Start(command string, args ...string) (*exec.Cmd, <-chan error, error) {
	child := exec.Command(command, args...)
	child.Stdout, child.Stderr = os.Stdout, os.Stderr
	if err := child.Start(); err != nil {
		return nil, nil, err
	}
	done := make(chan error, 1)
	go func() { done <- child.Wait() }()
	return child, done, nil
}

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
