package files

import (
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
)

// WriteFileWithMode writes a file and applies the requested mode even when it already exists
func WriteFileWithMode(path string, data []byte, mode os.FileMode) error {
	file, err := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_TRUNC, mode)
	if err != nil {
		return err
	}
	if err := file.Chmod(mode); err != nil {
		_ = file.Close()
		return err
	}
	_, writeErr := file.Write(data)
	closeErr := file.Close()
	if writeErr != nil {
		return writeErr
	}
	return closeErr
}

// LinkFile creates a symbolic link, replacing an existing non-directory destination
func LinkFile(source, destination string) error {
	if info, err := os.Stat(destination); err == nil && info.IsDir() {
		destination = filepath.Join(destination, filepath.Base(source))
	}
	if info, err := os.Lstat(destination); err == nil && info.IsDir() {
		return fmt.Errorf("cannot replace directory %s with a symlink", destination)
	} else if err != nil && !os.IsNotExist(err) {
		return err
	}
	if err := os.Remove(destination); err != nil && !os.IsNotExist(err) {
		return err
	}
	return os.Symlink(source, destination)
}

// CopyFile copies a regular file, following symbolic links
func CopyFile(source, destination string) error {
	info, err := os.Stat(source)
	if err != nil {
		return err
	}
	if !info.Mode().IsRegular() {
		return fmt.Errorf("source is not a regular file: %s", source)
	}
	return copyFile(source, destination, info)
}

// CopyDirectoryContents copies directory contents, including hidden files and symlinks
func CopyDirectoryContents(source, destination string) error {
	info, err := os.Stat(source)
	if err != nil {
		return fmt.Errorf("inspect source directory %s: %w", source, err)
	}
	if !info.IsDir() {
		return fmt.Errorf("source is not a directory: %s", source)
	}
	if err := os.MkdirAll(destination, 0o777); err != nil {
		return fmt.Errorf("create directory %s: %w", destination, err)
	}
	sourcePath, err := filepath.Abs(source)
	if err != nil {
		return err
	}
	sourcePath, err = filepath.EvalSymlinks(sourcePath)
	if err != nil {
		return err
	}
	destinationPath, err := filepath.Abs(destination)
	if err != nil {
		return err
	}
	destinationPath, err = filepath.EvalSymlinks(destinationPath)
	if err != nil {
		return err
	}
	relative, err := filepath.Rel(sourcePath, destinationPath)
	if err != nil {
		return err
	}
	if relative == "." || (relative != ".." && !strings.HasPrefix(relative, ".."+string(os.PathSeparator))) {
		return fmt.Errorf("destination is inside source directory: %s", destination)
	}
	return copyContents(source, destination)
}

func copyContents(source, destination string) error {
	entries, err := os.ReadDir(source)
	if err != nil {
		return fmt.Errorf("read directory %s: %w", source, err)
	}
	for _, entry := range entries {
		from := filepath.Join(source, entry.Name())
		to := filepath.Join(destination, entry.Name())
		info, err := os.Lstat(from)
		if err != nil {
			return err
		}
		switch {
		case info.IsDir():
			created := false
			if err := os.Mkdir(to, info.Mode().Perm()|0o700); err == nil {
				created = true
			} else if !os.IsExist(err) {
				return fmt.Errorf("create directory %s: %w", to, err)
			}
			destinationInfo, err := os.Stat(to)
			if err != nil || !destinationInfo.IsDir() {
				return fmt.Errorf("destination is not a directory: %s", to)
			}
			if err := copyContents(from, to); err != nil {
				return err
			}
			if created {
				mode := info.Mode().Perm() & destinationInfo.Mode().Perm()
				if err := os.Chmod(to, mode); err != nil {
					return err
				}
			}
		case info.Mode().IsRegular():
			if err := copyFile(from, to, info); err != nil {
				return err
			}
		case info.Mode()&os.ModeSymlink != 0:
			target, err := os.Readlink(from)
			if err != nil {
				return err
			}
			if existing, err := os.Lstat(to); err == nil {
				if existing.IsDir() {
					return fmt.Errorf("cannot overwrite directory %s with a symlink", to)
				}
				if err := os.Remove(to); err != nil {
					return err
				}
			} else if !os.IsNotExist(err) {
				return err
			}
			if err := os.Symlink(target, to); err != nil {
				return err
			}
		default:
			return fmt.Errorf("unsupported file type: %s", from)
		}
	}
	return nil
}

func copyFile(source, destination string, sourceInfo os.FileInfo) error {
	if destinationInfo, err := os.Stat(destination); err == nil && os.SameFile(sourceInfo, destinationInfo) {
		return fmt.Errorf("source and destination are the same file: %s", source)
	}
	input, err := os.Open(source)
	if err != nil {
		return err
	}
	defer input.Close()
	output, err := os.OpenFile(destination, os.O_WRONLY|os.O_CREATE|os.O_TRUNC, sourceInfo.Mode().Perm())
	if err != nil {
		return err
	}
	_, copyErr := io.Copy(output, input)
	closeErr := output.Close()
	if copyErr != nil {
		return copyErr
	}
	return closeErr
}
