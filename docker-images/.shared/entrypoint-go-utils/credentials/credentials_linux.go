package credentials

import (
	"fmt"
	"os"
	"os/user"
	"runtime"
	"strconv"
	"syscall"
	"unsafe"
)

// RunAsHomelab runs the callback on a dedicated Linux thread with homelab credentials
func RunAsHomelab(run func() error) error {
	if os.Geteuid() != 0 {
		return fmt.Errorf("entrypoint must run as root")
	}
	account, err := user.Lookup("homelab")
	if err != nil {
		return fmt.Errorf("look up homelab account: %w", err)
	}
	uid, err := strconv.ParseUint(account.Uid, 10, 32)
	if err != nil {
		return fmt.Errorf("parse homelab UID: %w", err)
	}
	if uid == 0 {
		return fmt.Errorf("homelab account must not have UID 0")
	}
	gid, err := strconv.ParseUint(account.Gid, 10, 32)
	if err != nil {
		return fmt.Errorf("parse homelab GID: %w", err)
	}
	groupIDs, err := account.GroupIds()
	if err != nil {
		return fmt.Errorf("look up homelab supplementary groups: %w", err)
	}
	groups := make([]uint32, len(groupIDs))
	for i, id := range groupIDs {
		parsed, err := strconv.ParseUint(id, 10, 32)
		if err != nil {
			return fmt.Errorf("parse homelab supplementary group ID: %w", err)
		}
		groups[i] = uint32(parsed)
	}
	type outcome struct {
		err        error
		panicValue any
	}
	done := make(chan outcome, 1)
	go func() {
		runtime.LockOSThread()
		// Leaving the thread locked makes the runtime retire it after this goroutine exits
		defer func() {
			if value := recover(); value != nil {
				done <- outcome{panicValue: value}
			}
			close(done)
		}()
		var errno syscall.Errno
		if len(groups) > 0 {
			_, _, errno = syscall.RawSyscall(syscall.SYS_SETGROUPS, uintptr(len(groups)), uintptr(unsafe.Pointer(&groups[0])), 0)
		} else {
			_, _, errno = syscall.RawSyscall(syscall.SYS_SETGROUPS, 0, 0, 0)
		}
		runtime.KeepAlive(groups)
		if errno != 0 {
			done <- outcome{err: fmt.Errorf("set homelab supplementary groups: %w", errno)}
			return
		}
		_, _, errno = syscall.RawSyscall(syscall.SYS_SETRESGID, uintptr(gid), uintptr(gid), uintptr(gid))
		if errno != 0 {
			done <- outcome{err: fmt.Errorf("set homelab GID: %w", errno)}
			return
		}
		_, _, errno = syscall.RawSyscall(syscall.SYS_SETRESUID, uintptr(uid), uintptr(uid), uintptr(uid))
		if errno != 0 {
			done <- outcome{err: fmt.Errorf("set homelab UID: %w", errno)}
			return
		}
		done <- outcome{err: run()}
	}()
	result, ok := <-done
	if !ok {
		return fmt.Errorf("homelab callback exited without returning")
	}
	if result.panicValue != nil {
		panic(result.panicValue)
	}
	return result.err
}
