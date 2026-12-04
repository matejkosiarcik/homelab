package wait

import (
	"context"
	"errors"
	"fmt"
	"time"
)

// Until retries check immediately and then at interval until it succeeds or ctx ends
func Until(ctx context.Context, interval time.Duration, check func(context.Context) error) error {
	if interval <= 0 {
		return fmt.Errorf("retry interval must be positive")
	}

	var lastErr error
	for {
		if err := ctx.Err(); err != nil {
			return fmt.Errorf("readiness check stopped: %w", errors.Join(err, lastErr))
		}
		lastErr = check(ctx)
		if err := ctx.Err(); err != nil {
			return fmt.Errorf("readiness check stopped: %w", errors.Join(err, lastErr))
		}
		if lastErr == nil {
			return nil
		}

		timer := time.NewTimer(interval)
		select {
		case <-ctx.Done():
			timer.Stop()
			return fmt.Errorf("readiness check stopped: %w", errors.Join(ctx.Err(), lastErr))
		case <-timer.C:
		}
	}
}
