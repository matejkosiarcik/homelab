package main

import (
	"bufio"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/user"
	"regexp"
	"strconv"
	"strings"
	"syscall"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

var sambaVolumeDirectories = []string{
	"/data",
	"/homelab/logs/samba_exporter",
	"/homelab/logs/healthcheck",
	"/homelab/logs/samba_smbd",
	"/homelab/logs/samba_statusd",
}

// runAsHomelab changes credentials for every Go thread, so concurrent work must not require root
func runAsHomelab(run func() error) (result error) {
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

func accountExists(path, name string) (bool, error) {
	pattern, err := regexp.Compile("^" + name + ":")
	if err != nil {
		return false, fmt.Errorf("compile account pattern for %s: %w", name, err)
	}
	file, err := os.Open(path)
	if err != nil {
		return false, fmt.Errorf("open account file %s: %w", path, err)
	}
	defer file.Close()
	scanner := bufio.NewScanner(file)
	for scanner.Scan() {
		if pattern.MatchString(scanner.Text()) {
			return true, nil
		}
	}
	if err := scanner.Err(); err != nil {
		return false, fmt.Errorf("read account file %s: %w", path, err)
	}
	return false, nil
}

func startLogForwarder(source, output string) error {
	command := `sh -c 'datetime_format="+%Y-%m-%dT%H:%M:%S.%3NZ"; while true; do
		tail -n 0 -F "` + source + `" >>"` + output + `" || {
			printf "%s [WARNING]: Log forwarder for %s stopped; retrying in 1 second\n" "$(date -u "${datetime_format}")" "` + source + `" >&2
			sleep 1
		}
	done'`
	child := exec.Command("su", "--shell=/bin/sh", "--command="+command, "homelab")
	child.Stdout, child.Stderr = os.Stdout, os.Stderr
	return child.Start()
}

func startBackground(command string) error {
	child := exec.Command("sh", "-c", command)
	child.Stdout, child.Stderr = os.Stdout, os.Stderr
	return child.Start()
}

func run() error {
	// su --shell='/bin/sh' --command='
	//     set -e
	//     . "/homelab/check-volume.sh"
	//     check_volume_directory "rw" "/data"
	//     check_volume_directory "rw" "/homelab/logs/samba_exporter"
	//     check_volume_directory "rw" "/homelab/logs/healthcheck"
	//     check_volume_directory "rw" "/homelab/logs/samba_smbd"
	//     check_volume_directory "rw" "/homelab/logs/samba_statusd"
	// ' 'homelab'
	if err := runAsHomelab(func() error {
		return volume.CheckWritableDirectories(sambaVolumeDirectories...)
	}); err != nil {
		return err
	}

	// if [ ! -d '/var/lib/samba' ]; then
	//     log ERROR 'Directory "/var/lib/samba" not found'
	//     exit 1
	// fi
	info, err := os.Stat("/var/lib/samba")
	if err != nil || !info.IsDir() {
		return fmt.Errorf("Directory \"/var/lib/samba\" not found")
	}

	// if ! grep -Eq "^${SAMBA_GROUP}:" '/etc/group'; then
	//     log ERROR "$(printf 'Group %s not available' "${SAMBA_GROUP}")"
	//     exit 1
	// fi
	// if ! grep -Eq "^${SAMBA_USERNAME}:" '/etc/passwd'; then
	//     log ERROR "$(printf 'User %s not available' "${SAMBA_GROUP}")"
	//     exit 1
	// fi
	group, ok := os.LookupEnv("SAMBA_GROUP")
	if !ok {
		return fmt.Errorf("SAMBA_GROUP is unset")
	}
	exists, err := accountExists("/etc/group", group)
	if err != nil {
		return err
	}
	if !exists {
		return fmt.Errorf("Group %s not available", group)
	}
	username, ok := os.LookupEnv("SAMBA_USERNAME")
	if !ok {
		return fmt.Errorf("SAMBA_USERNAME is unset")
	}
	exists, err = accountExists("/etc/passwd", username)
	if err != nil {
		return err
	}
	if !exists {
		return fmt.Errorf("User %s not available", group)
	}

	// samba_default_logfile='/var/log/samba/samba_smbd.log'
	// samba_smbd_logfile_original='/var/log/samba_smbd/samba_smbd.log'
	// samba_statusd_logfile_original='/var/log/samba_statusd/samba_statusd.log'
	// samba_exporter_logfile_original='/var/log/samba_exporter/samba_exporter.log'
	// samba_smbd_logfile_out='/homelab/logs/samba_smbd/samba_smbd.log'
	// samba_statusd_logfile_out='/homelab/logs/samba_statusd/samba_statusd.log'
	// samba_exporter_logfile_out='/homelab/logs/samba_exporter/samba_exporter.log'
	defaultLog := "/var/log/samba/samba_smbd.log"
	smbdLog := "/var/log/samba_smbd/samba_smbd.log"
	statusdLog := "/var/log/samba_statusd/samba_statusd.log"
	exporterLog := "/var/log/samba_exporter/samba_exporter.log"

	// for samba_logfile in "${samba_default_logfile}" "${samba_smbd_logfile_original}" "${samba_statusd_logfile_original}" "${samba_exporter_logfile_original}"; do
	//     install --mode=0644 '/dev/null' "${samba_logfile}"
	// done
	for _, path := range []string{defaultLog, smbdLog, statusdLog, exporterLog} {
		if err := files.WriteFileWithMode(path, nil, 0o644); err != nil {
			return err
		}
	}

	// start_log_forwarder "${samba_smbd_logfile_original}" "${samba_smbd_logfile_out}"
	// start_log_forwarder "${samba_statusd_logfile_original}" "${samba_statusd_logfile_out}"
	// start_log_forwarder "${samba_exporter_logfile_original}" "${samba_exporter_logfile_out}"
	for _, pair := range [][2]string{
		{smbdLog, "/homelab/logs/samba_smbd/samba_smbd.log"},
		{statusdLog, "/homelab/logs/samba_statusd/samba_statusd.log"},
		{exporterLog, "/homelab/logs/samba_exporter/samba_exporter.log"},
	} {
		if err := startLogForwarder(pair[0], pair[1]); err != nil {
			return err
		}
	}

	// samba_config_input_file='/homelab/smb.conf'
	// samba_config_output_file='/homelab/tmpfs/smb.conf'
	// samba_config_temporary_file="${samba_config_output_file}.tmp"
	// su --shell='/bin/sh' --command="sh -c 'envsubst -no-digit -no-unset -no-empty -i \"${samba_config_input_file}\" -o \"${samba_config_temporary_file}\"'" 'homelab' || {
	//     rm -f "${samba_config_temporary_file}"
	//     log ERROR "$(printf 'An error happened during processing of %s to %s' "${samba_config_input_file}" "${samba_config_output_file}")"
	//     exit 1
	// }
	if err := runAsHomelab(func() error {
		return envsubst.RenderFile("/homelab/smb.conf", "/homelab/tmpfs/smb.conf.tmp")
	}); err != nil {
		_ = os.Remove("/homelab/tmpfs/smb.conf.tmp")
		return fmt.Errorf("An error happened during processing of /homelab/smb.conf to /homelab/tmpfs/smb.conf: %w", err)
	}

	// su --shell='/bin/sh' --command="sh -c 'install --mode=0444 \"${samba_config_temporary_file}\" \"${samba_config_output_file}\"'" 'homelab'
	// su --shell='/bin/sh' --command="sh -c 'rm -f \"${samba_config_temporary_file}\"'" 'homelab'
	if err := runAsHomelab(func() error {
		data, err := os.ReadFile("/homelab/tmpfs/smb.conf.tmp")
		if err != nil {
			return err
		}
		if err := os.Remove("/homelab/tmpfs/smb.conf"); err != nil && !os.IsNotExist(err) {
			return err
		}
		if err := files.WriteFileWithMode("/homelab/tmpfs/smb.conf", data, 0o444); err != nil {
			return err
		}
		if err := os.Remove("/homelab/tmpfs/smb.conf.tmp"); err != nil && !os.IsNotExist(err) {
			return err
		}
		return nil
	}); err != nil {
		return err
	}

	// printf '%s\n%s\n' "${SAMBA_PASSWORD}" "${SAMBA_PASSWORD}" | smbpasswd -s -c "${samba_config_output_file}" -a "${SAMBA_USERNAME}"
	password, ok := os.LookupEnv("SAMBA_PASSWORD")
	if !ok {
		return fmt.Errorf("SAMBA_PASSWORD is unset")
	}
	passwd := exec.Command("smbpasswd", "-s", "-c", "/homelab/tmpfs/smb.conf", "-a", username)
	passwd.Stdin = strings.NewReader(password + "\n" + password + "\n")
	passwd.Stdout, passwd.Stderr = os.Stdout, os.Stderr
	if err := passwd.Run(); err != nil {
		return err
	}

	// testparm -s "${samba_config_output_file}" || {
	//     log ERROR "$(printf 'Program "testparm -s" failed with status %s. Review samba config.' "${?}")"
	//     exit 1
	// }
	if err := process.Run("testparm", "-s", "/homelab/tmpfs/smb.conf"); err != nil {
		return fmt.Errorf("Program \"testparm -s\" failed with status %d. Review samba config.", process.ExitCode(err))
	}

	// log INFO 'Starting Samba status daemon and Prometheus exporter'
	// (sleep 1 && nohup 'samba_statusd' -log-file-path "${samba_statusd_logfile_original}" -log-level Information) &
	// (sleep 2 && nohup 'samba_exporter' -log-file-path "${samba_exporter_logfile_original}" -log-level Information -not-expose-pid-data) &
	logging.Info("Starting Samba status daemon and Prometheus exporter")
	if err := startBackground(`sleep 1 && nohup samba_statusd -log-file-path /var/log/samba_statusd/samba_statusd.log -log-level Information`); err != nil {
		return err
	}
	if err := startBackground(`sleep 2 && nohup samba_exporter -log-file-path /var/log/samba_exporter/samba_exporter.log -log-level Information -not-expose-pid-data`); err != nil {
		return err
	}

	// exec smbd --foreground --no-process-group --configfile="${samba_config_output_file}"
	return process.Exec("smbd", "--foreground", "--no-process-group", "--configfile=/homelab/tmpfs/smb.conf")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
