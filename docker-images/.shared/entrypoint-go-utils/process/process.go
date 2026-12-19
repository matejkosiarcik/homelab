package process

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"syscall"
)

// Run executes a child with inherited standard input and output
func Run(command string, args ...string) error {
	return RunCommand(exec.Command(command, args...))
}

// RunCommand executes a configured child with inherited standard input and output
func RunCommand(command *exec.Cmd) error {
	command.Stdin, command.Stdout, command.Stderr = os.Stdin, os.Stdout, os.Stderr
	return command.Run()
}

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

// SleepForever blocks without a child process and exits with a shell-compatible status on SIGINT or SIGTERM
func SleepForever() {
	shutdown := make(chan os.Signal, 1)
	signal.Notify(shutdown, syscall.SIGINT, syscall.SIGTERM)
	received := (<-shutdown).(syscall.Signal)
	os.Exit(128 + int(received))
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
