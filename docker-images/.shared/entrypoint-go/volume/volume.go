package volume

import (
	"fmt"
	"os"
)

func CheckWritableDirectory(path string) error {
	return checkDirectory(path, true)
}

func CheckReadOnlyDirectory(path string) error {
	return checkDirectory(path, false)
}

func checkDirectory(path string, writable bool) error {
	info, err := os.Stat(path)
	if err != nil || !info.IsDir() {
		return fmt.Errorf("volume directory does not exist: %s", path)
	}

	probe, err := os.MkdirTemp(path, ".homelab-write-check.")
	if err != nil {
		if writable {
			return fmt.Errorf("volume directory must be writable: %s: %w", path, err)
		}
		return nil
	}
	if err := os.Remove(probe); err != nil {
		return fmt.Errorf("remove volume write check: %w", err)
	}
	if !writable {
		return fmt.Errorf("volume directory must not be writable: %s", path)
	}
	return nil
}

func CheckWritableFile(path string) error {
	return checkFile(path, true)
}

func CheckReadOnlyFile(path string) error {
	return checkFile(path, false)
}

func checkFile(path string, writable bool) error {
	info, err := os.Stat(path)
	if err != nil || !info.Mode().IsRegular() {
		return fmt.Errorf("volume file does not exist: %s", path)
	}

	file, err := os.OpenFile(path, os.O_WRONLY|os.O_APPEND, 0)
	if err != nil {
		if writable {
			return fmt.Errorf("volume file must be writable: %s: %w", path, err)
		}
		return nil
	}
	if err := file.Close(); err != nil {
		return fmt.Errorf("close volume write check: %w", err)
	}
	if !writable {
		return fmt.Errorf("volume file must not be writable: %s", path)
	}
	return nil
}
