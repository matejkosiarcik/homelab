package main

import (
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"syscall"

	"homelab/entrypointutils/fswatch"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'ro' '/homelab/data'
	if err := volume.CheckReadOnlyDirectory("/homelab/data"); err != nil {
		return err
	}

	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// sh '/homelab/main.sh'
	initial := exec.Command("sh", "/homelab/main.sh")
	initial.Stdin, initial.Stdout, initial.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := initial.Run(); err != nil {
		return err
	}

	// inotifywait --monitor --recursive --event attrib,close_write,create,delete,modify,move --format '%w%f' '/homelab/data' | xargs -n1 sh '/homelab/main.sh' &
	watcher, err := fswatch.New("/homelab/data", fswatch.Attributes|fswatch.CloseWrite|fswatch.Create|fswatch.Delete|fswatch.Modify|fswatch.Move, true)
	if err != nil {
		return err
	}
	defer watcher.Close()

	reader, writer, err := os.Pipe()
	if err != nil {
		return err
	}
	defer reader.Close()
	defer writer.Close()
	worker := exec.Command("xargs", "-n1", "sh", "/homelab/main.sh")
	worker.Stdin, worker.Stdout, worker.Stderr = reader, os.Stdout, os.Stderr
	if err := worker.Start(); err != nil {
		return err
	}
	if err := reader.Close(); err != nil {
		_ = worker.Process.Kill()
		_ = worker.Wait()
		return err
	}
	workerDone := make(chan error, 1)
	go func() { workerDone <- worker.Wait() }()
	watcherDone := make(chan error, 1)
	go func() {
		watcherDone <- watcher.Watch(func(path string, _ fswatch.Events) error {
			if _, err := fmt.Fprintln(writer, path); err != nil {
				return fmt.Errorf("send file change to worker: %w", err)
			}
			return nil
		})
	}()
	defer func() {
		_ = watcher.Close()
		if workerDone != nil {
			_ = worker.Process.Signal(syscall.SIGTERM)
		}
		_ = writer.Close()
		if workerDone != nil {
			<-workerDone
		}
		if watcherDone != nil {
			<-watcherDone
		}
	}()

	// exec sleep infinity
	termination := make(chan os.Signal, 1)
	signal.Notify(termination, syscall.SIGTERM, syscall.SIGINT)
	defer signal.Stop(termination)
	select {
	case <-termination:
		return nil
	case err := <-watcherDone:
		watcherDone = nil
		if err != nil {
			return fmt.Errorf("watch ZIM files: %w", err)
		}
		return fmt.Errorf("ZIM file watcher stopped")
	case err := <-workerDone:
		workerDone = nil
		if err != nil {
			return fmt.Errorf("ZIM file update worker stopped: %w", err)
		}
		return fmt.Errorf("ZIM file update worker stopped")
	}
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(process.ExitCode(err))
	}
}
