package fswatch

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"syscall"
)

// Events identifies the file changes to monitor
type Events uint32

const (
	Attributes Events = syscall.IN_ATTRIB
	CloseWrite Events = syscall.IN_CLOSE_WRITE
	Create     Events = syscall.IN_CREATE
	Delete     Events = syscall.IN_DELETE
	Modify     Events = syscall.IN_MODIFY
	Move       Events = syscall.IN_MOVED_FROM | syscall.IN_MOVED_TO
)

// Watcher monitors a directory and, optionally, its descendants
type Watcher struct {
	fd          int
	file        *os.File
	root        string
	events      Events
	recursive   bool
	directories map[int32]string
}

// New watches a directory for the requested events, optionally including its subdirectories
func New(root string, events Events, recursive bool) (*Watcher, error) {
	fd, err := syscall.InotifyInit1(syscall.IN_CLOEXEC | syscall.IN_NONBLOCK)
	if err != nil {
		return nil, fmt.Errorf("initialize file watcher: %w", err)
	}
	watcher := &Watcher{
		fd:          fd,
		file:        os.NewFile(uintptr(fd), "inotify"),
		root:        filepath.Clean(root),
		events:      events,
		recursive:   recursive,
		directories: make(map[int32]string),
	}
	if err := watcher.addTree(watcher.root); err != nil {
		watcher.Close()
		return nil, err
	}
	if len(watcher.directories) == 0 {
		watcher.Close()
		return nil, fmt.Errorf("watch directory does not exist: %s", watcher.root)
	}
	return watcher, nil
}

// Close stops the watcher and interrupts a blocked Watch call
func (w *Watcher) Close() error {
	return w.file.Close()
}

func (w *Watcher) addTree(root string) error {
	return filepath.WalkDir(root, func(path string, entry fs.DirEntry, err error) error {
		if errors.Is(err, os.ErrNotExist) {
			return nil
		}
		if err != nil {
			return fmt.Errorf("inspect watch directory %s: %w", path, err)
		}
		if !entry.IsDir() {
			return nil
		}
		mask := uint32(w.events) | syscall.IN_DELETE_SELF | syscall.IN_MOVE_SELF | syscall.IN_ONLYDIR | syscall.IN_DONT_FOLLOW
		if w.recursive {
			mask |= syscall.IN_CREATE | syscall.IN_DELETE | syscall.IN_MOVED_FROM | syscall.IN_MOVED_TO
		}
		descriptor, err := syscall.InotifyAddWatch(w.fd, path, mask)
		if errors.Is(err, os.ErrNotExist) {
			return nil
		}
		if err != nil {
			return fmt.Errorf("watch directory %s: %w", path, err)
		}
		w.directories[int32(descriptor)] = path
		if !w.recursive {
			return filepath.SkipDir
		}
		return nil
	})
}

func (w *Watcher) removeTree(root string) error {
	for descriptor, path := range w.directories {
		if path != root && !strings.HasPrefix(path, root+string(os.PathSeparator)) {
			continue
		}
		if _, err := syscall.InotifyRmWatch(w.fd, uint32(descriptor)); err != nil && !errors.Is(err, syscall.EINVAL) {
			return fmt.Errorf("stop watching directory %s: %w", path, err)
		}
		delete(w.directories, descriptor)
	}
	return nil
}

// Watch calls handle for each requested event until the watcher is closed or an error occurs
func (w *Watcher) Watch(handle func(path string, events Events) error) error {
	buffer := make([]byte, 64*1024)
	for {
		n, err := w.file.Read(buffer)
		if err != nil {
			return err
		}
		for offset := 0; offset < n; {
			if n-offset < syscall.SizeofInotifyEvent {
				return fmt.Errorf("incomplete file watch event")
			}
			header := buffer[offset : offset+syscall.SizeofInotifyEvent]
			descriptor := int32(binary.NativeEndian.Uint32(header[0:4]))
			mask := binary.NativeEndian.Uint32(header[4:8])
			length := int(binary.NativeEndian.Uint32(header[12:16]))
			offset += syscall.SizeofInotifyEvent
			if length > n-offset {
				return fmt.Errorf("incomplete file watch event name")
			}
			name := string(bytes.TrimRight(buffer[offset:offset+length], "\x00"))
			offset += length

			if mask&syscall.IN_Q_OVERFLOW != 0 {
				return fmt.Errorf("file watch event queue overflow")
			}
			directory, exists := w.directories[descriptor]
			if !exists {
				continue
			}
			if mask&syscall.IN_IGNORED != 0 {
				delete(w.directories, descriptor)
				if directory == w.root {
					return fmt.Errorf("root watch directory was removed: %s", w.root)
				}
				continue
			}
			if directory == w.root && mask&(syscall.IN_DELETE_SELF|syscall.IN_MOVE_SELF) != 0 {
				return fmt.Errorf("root watch directory was removed or moved: %s", w.root)
			}
			path := directory + string(os.PathSeparator)
			if name != "" {
				path = filepath.Join(directory, name)
			}
			if w.recursive && mask&syscall.IN_ISDIR != 0 {
				if mask&(syscall.IN_CREATE|syscall.IN_MOVED_TO) != 0 {
					if err := w.addTree(path); err != nil {
						return err
					}
				}
				if mask&(syscall.IN_DELETE|syscall.IN_MOVED_FROM) != 0 {
					if err := w.removeTree(path); err != nil {
						return err
					}
				}
			}
			if events := Events(mask) & w.events; events != 0 {
				if err := handle(path, events); err != nil {
					return err
				}
			}
		}
	}
}
