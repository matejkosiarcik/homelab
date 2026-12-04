package files

import (
	"fmt"
	"os"
	"os/exec"
)

// CopyDirectoryContents uses cp -R to include hidden files and preserve symlinks
func CopyDirectoryContents(source, destination string) error {
	if err := os.MkdirAll(destination, 0o777); err != nil {
		return fmt.Errorf("create directory %s: %w", destination, err)
	}

	cmd := exec.Command("cp", "-R", source+string(os.PathSeparator)+".", destination)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("copy %s to %s: %w", source, destination, err)
	}
	return nil
}
