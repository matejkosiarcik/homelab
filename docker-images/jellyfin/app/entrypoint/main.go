package main

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"runtime"
	"strings"
	"syscall"
	"time"

	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/status"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

const configFile = "/config/config/system.xml"

func setup() error {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	if err := wait.Until(ctx, time.Second, func(context.Context) error {
		content, err := os.ReadFile(configFile)
		if err != nil {
			return fmt.Errorf("read Jellyfin config: %w", err)
		}
		if !strings.Contains(string(content), "\n") {
			return fmt.Errorf("Jellyfin config has no complete lines")
		}
		return nil
	}); err != nil {
		return fmt.Errorf("wait for Jellyfin config: %w", err)
	}
	logging.Info("Config file found")
	time.Sleep(5 * time.Second)
	content, err := os.ReadFile(configFile)
	if err != nil {
		return fmt.Errorf("read Jellyfin config: %w", err)
	}
	updated := strings.ReplaceAll(string(content), "<EnableMetrics>false</EnableMetrics>", "<EnableMetrics>true</EnableMetrics>")
	if !strings.Contains(updated, "<EnableMetrics>true</EnableMetrics>") {
		return fmt.Errorf("failed to enable prometheus metrics")
	}
	if err := os.WriteFile(configFile, []byte(updated), 0); err != nil {
		return fmt.Errorf("write Jellyfin config: %w", err)
	}
	logging.Info("Successfully enabled prometheus metrics")
	return status.Started()
}

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// chmod 0644 '/homelab/tmpfs/status.txt'
	if err := status.Starting(); err != nil {
		return err
	}

	// Run Jellyfin setup in the background
	go func() {
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()
		if err := setup(); err != nil {
			logging.Error(fmt.Sprintf("Jellyfin setup failed: %v", err))
		}
	}()

	// exec '/jellyfin/jellyfin'
	termination := make(chan os.Signal, 1)
	signal.Notify(termination, syscall.SIGTERM, syscall.SIGINT)
	defer signal.Stop(termination)
	logging.Info("Starting Jellyfin")
	child, done, err := process.Start("/jellyfin/jellyfin")
	if err != nil {
		return err
	}
	for {
		select {
		case sig := <-termination:
			if err := child.Process.Signal(sig); err != nil && err != os.ErrProcessDone {
				logging.Error(fmt.Sprintf("signal Jellyfin: %v", err))
			}
		case err := <-done:
			return err
		}
	}
}

func main() { entrypoint.MainWithExitCode(run) }
