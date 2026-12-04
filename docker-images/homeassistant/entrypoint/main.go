package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func linkRegularFiles(source, destination string) error {
	info, err := os.Lstat(source)
	if err != nil {
		return err
	}
	if !info.IsDir() {
		return nil
	}
	entries, err := os.ReadDir(source)
	if err != nil {
		return err
	}
	for _, entry := range entries {
		info, err := entry.Info()
		if err != nil {
			return err
		}
		if !info.Mode().IsRegular() {
			continue
		}
		from := filepath.Join(source, entry.Name())
		to := filepath.Join(destination, entry.Name())
		if info, err := os.Stat(to); err == nil && info.IsDir() {
			to = filepath.Join(to, entry.Name())
		}
		if info, err := os.Lstat(to); err == nil && info.IsDir() {
			return fmt.Errorf("cannot replace directory %s with a symlink", to)
		} else if err != nil && !os.IsNotExist(err) {
			return err
		}
		if err := os.Remove(to); err != nil && !os.IsNotExist(err) {
			return err
		}
		if err := os.Symlink(from, to); err != nil {
			return err
		}
	}
	return nil
}

func removeManagedScripts(directory, targetPrefix string) error {
	info, err := os.Lstat(directory)
	if err != nil {
		return err
	}
	if !info.IsDir() {
		return nil
	}
	entries, err := os.ReadDir(directory)
	if err != nil {
		return err
	}
	for _, entry := range entries {
		if entry.Type()&os.ModeSymlink == 0 {
			continue
		}
		path := filepath.Join(directory, entry.Name())
		target, err := os.Readlink(path)
		if err != nil {
			return err
		}
		if strings.HasPrefix(target, targetPrefix) {
			if err := os.Remove(path); err != nil {
				return err
			}
		}
	}
	return nil
}

func run() error {
	// check_volume_directory 'rw' '/config'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/config", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// find '/homelab/config' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/$(basename "${1}")" "/config/$(basename "${1}")"' - {} \;
	if err := linkRegularFiles("/homelab/config", "/config"); err != nil {
		return err
	}

	// rm -rf '/config/dashboards'
	// mkdir -p '/config/dashboards'
	// find '/homelab/config/dashboards' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/dashboards/$(basename "${1}")" "/config/dashboards/$(basename "${1}")"' - {} \;
	if err := os.RemoveAll("/config/dashboards"); err != nil {
		return err
	}
	if err := os.MkdirAll("/config/dashboards", 0o777); err != nil {
		return err
	}
	if err := linkRegularFiles("/homelab/config/dashboards", "/config/dashboards"); err != nil {
		return err
	}

	// mkdir -p '/config/scripts'
	// find '/config/scripts' -type l -mindepth 1 -maxdepth 1 -exec sh -c 'case "$(readlink "${1}")" in "/homelab/config/scripts/"*) rm -f "${1}" ;; esac' - {} \;
	// find '/homelab/config/scripts' -type f -mindepth 1 -maxdepth 1 -exec sh -c 'ln -sf "/homelab/config/scripts/$(basename "${1}")" "/config/scripts/$(basename "${1}")"' - {} \;
	if err := os.MkdirAll("/config/scripts", 0o777); err != nil {
		return err
	}
	if err := removeManagedScripts("/config/scripts", "/homelab/config/scripts/"); err != nil {
		return err
	}
	if err := linkRegularFiles("/homelab/config/scripts", "/config/scripts"); err != nil {
		return err
	}

	// exec '/init'
	return process.Exec("/init")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}
