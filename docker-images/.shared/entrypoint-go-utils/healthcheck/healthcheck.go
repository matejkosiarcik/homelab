package healthcheck

import (
	"context"
	"fmt"
	"os/exec"
	"time"

	"homelab/entrypointutils/wait"
)

// Check runs the shared healthcheck executable for the requested endpoints
func Check(ctx context.Context, endpoints ...string) error {
	args := make([]string, 0, len(endpoints)*2)
	for _, endpoint := range endpoints {
		args = append(args, "--endpoint", endpoint)
	}
	command := exec.CommandContext(ctx, "healthcheck", args...)
	return command.Run()
}

// Until retries the shared healthcheck every second until it succeeds or the timeout expires
func Until(timeout time.Duration, endpoints ...string) error {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	err := wait.Until(ctx, time.Second, func(ctx context.Context) error {
		return Check(ctx, endpoints...)
	})
	if err != nil && ctx.Err() == context.DeadlineExceeded {
		return fmt.Errorf("healthcheck did not succeed within %s: %w", timeout, err)
	}
	return err
}
