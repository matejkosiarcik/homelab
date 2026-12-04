package healthcheck

import (
	"context"
	"os"
	"os/exec"
)

// Check runs the shared healthcheck executable for the requested endpoints
func Check(ctx context.Context, quiet bool, endpoints ...string) error {
	args := make([]string, 0, len(endpoints)*2)
	for _, endpoint := range endpoints {
		args = append(args, "--endpoint", endpoint)
	}
	command := exec.CommandContext(ctx, "healthcheck", args...)
	if !quiet {
		command.Stdout, command.Stderr = os.Stdout, os.Stderr
	}
	return command.Run()
}
