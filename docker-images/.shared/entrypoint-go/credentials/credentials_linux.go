package credentials

import (
	"errors"
	"fmt"
	"os"
	"os/user"
	"strconv"
	"syscall"
)

// RunAsHomelab temporarily changes the process credentials and environment to those of homelab
// The caller must prevent concurrent credential changes and work that depends on root privileges
func RunAsHomelab(run func() error) (result error) {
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
	gid, err := strconv.ParseUint(account.Gid, 10, 32)
	if err != nil {
		return fmt.Errorf("parse homelab GID: %w", err)
	}
	groupIDs, err := account.GroupIds()
	if err != nil {
		return fmt.Errorf("look up homelab supplementary groups: %w", err)
	}
	groups := make([]int, len(groupIDs))
	for i, groupID := range groupIDs {
		parsed, err := strconv.ParseUint(groupID, 10, 32)
		if err != nil {
			return fmt.Errorf("parse homelab supplementary group ID: %w", err)
		}
		groups[i] = int(parsed)
	}
	oldGroups, err := os.Getgroups()
	if err != nil {
		return fmt.Errorf("get current supplementary groups: %w", err)
	}
	oldUID, oldGID := os.Geteuid(), os.Getegid()

	// Restore root before restoring groups, including when a switch or the operation fails
	defer func() {
		if err := syscall.Seteuid(oldUID); err != nil {
			result = errors.Join(result, fmt.Errorf("restore effective UID: %w", err))
		}
		if err := syscall.Setegid(oldGID); err != nil {
			result = errors.Join(result, fmt.Errorf("restore effective GID: %w", err))
		}
		if err := syscall.Setgroups(oldGroups); err != nil {
			result = errors.Join(result, fmt.Errorf("restore supplementary groups: %w", err))
		}
	}()
	if err := syscall.Setgroups(groups); err != nil {
		return fmt.Errorf("set homelab supplementary groups: %w", err)
	}
	if err := syscall.Setegid(int(gid)); err != nil {
		return fmt.Errorf("set homelab effective GID: %w", err)
	}
	if err := syscall.Seteuid(int(uid)); err != nil {
		return fmt.Errorf("set homelab effective UID: %w", err)
	}

	// Match the environment set by su for the original homelab commands
	for name, value := range map[string]string{
		"HOME":    account.HomeDir,
		"LOGNAME": account.Username,
		"MAIL":    "/var/mail/" + account.Username,
		"SHELL":   "/bin/sh",
		"USER":    account.Username,
	} {
		previous, existed := os.LookupEnv(name)
		defer func() {
			var err error
			if existed {
				err = os.Setenv(name, previous)
			} else {
				err = os.Unsetenv(name)
			}
			if err != nil {
				result = errors.Join(result, fmt.Errorf("restore %s environment variable: %w", name, err))
			}
		}()
		if err := os.Setenv(name, value); err != nil {
			return fmt.Errorf("set %s environment variable: %w", name, err)
		}
	}
	return run()
}
