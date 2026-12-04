package main

import (
	"encoding/base64"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/a8m/envsubst/parse"
	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// mkdir -p '/opt/couchdb/etc/local.d'
	// cp -R '/homelab/original/opt/couchdb/etc/local.d/.' '/opt/couchdb/etc/local.d'
	if err := files.CopyDirectoryContents("/homelab/original/opt/couchdb/etc/local.d", "/opt/couchdb/etc/local.d"); err != nil {
		return err
	}

	// HMAC_KEY_BASE64="$(printf '%s' "${HMAC_KEY}" | base64)"
	// export HMAC_KEY_BASE64
	key, ok := os.LookupEnv("HMAC_KEY")
	if !ok {
		return fmt.Errorf("HMAC_KEY unset")
	}
	encoded := base64.StdEncoding.EncodeToString([]byte(key))
	var wrapped strings.Builder
	for len(encoded) > 76 {
		wrapped.WriteString(encoded[:76])
		wrapped.WriteByte('\n')
		encoded = encoded[76:]
	}
	wrapped.WriteString(encoded)
	if err := os.Setenv("HMAC_KEY_BASE64", wrapped.String()); err != nil {
		return err
	}

	// tmpdir="$(mktemp -d)"
	// config_file='/opt/couchdb/etc/local.d/jwt.ini'
	// config_file_tmp="${tmpdir}/jwt.ini"
	config := "/opt/couchdb/etc/local.d/jwt.ini"
	tmpdir, err := os.MkdirTemp(filepath.Dir(config), ".homelab-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(tmpdir)

	temporaryConfig := filepath.Join(tmpdir, "jwt.ini")

	// envsubst -no-digit -no-unset -no-empty -i "${config_file}" -o "${config_file_tmp}" || {
	input, err := os.ReadFile(config)
	if err != nil {
		return err
	}
	parser := parse.Parser{Name: "string", Env: os.Environ(), Restrict: &parse.Restrictions{NoUnset: true, NoEmpty: true, NoDigit: true}, Mode: parse.AllErrors}
	result, err := parser.Parse(string(input))
	if err != nil {
		return fmt.Errorf("An error happened during processing of %s to %s: %w", config, temporaryConfig, err)
	}
	if err := os.WriteFile(temporaryConfig, []byte(result), 0o666); err != nil {
		return err
	}

	// mv "${config_file_tmp}" "${config_file}"
	if err := os.Rename(temporaryConfig, config); err != nil {
		return err
	}

	// rm -rf "${tmpdir}"
	if err := os.RemoveAll(tmpdir); err != nil {
		return err
	}

	// exec tini -- '/docker-entrypoint.sh' '/opt/couchdb/bin/couchdb'
	return process.Exec("tini", "--", "/docker-entrypoint.sh", "/opt/couchdb/bin/couchdb")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
