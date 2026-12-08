package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func runCommand(directory, name string, args ...string) error {
	command := exec.Command(name, args...)
	command.Dir = directory
	return process.RunCommand(command)
}

func enableMongoTLS(path string) error {
	info, err := os.Stat(path)
	if err != nil || !info.Mode().IsRegular() {
		return nil
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	uriLine := regexp.MustCompile(`^(db|statdb)\.mongo\.uri=`)
	tlsSetting := regexp.MustCompile(`([?&])tls\\?=(true|false)`)
	tlsEnabled := regexp.MustCompile(`[?&]tls\\?=true`)
	validLine := regexp.MustCompile(`^(db|statdb)\.mongo\.uri=.*[?&]tls\\?=true([&]|$)`)
	lines := strings.Split(string(data), "\n")
	valid := 0
	for i, line := range lines {
		if !uriLine.MatchString(line) {
			continue
		}
		line = tlsSetting.ReplaceAllString(line, `${1}tls\=true`)
		if !tlsEnabled.MatchString(line) {
			separator := "?"
			if strings.Contains(line, "?") {
				separator = "&"
			}
			line += separator + `tls\=true`
		}
		lines[i] = line
		if validLine.MatchString(line) {
			valid++
		}
	}
	if valid != 2 {
		return fmt.Errorf("Could not enable TLS in both MongoDB URIs")
	}
	return os.WriteFile(path, []byte(strings.Join(lines, "\n")), 0o666)
}

func prepareCertificate() error {
	const directory = "/config/data/custom-certificates"
	if _, err := os.Stat(directory); err == nil {
		return nil
	} else if !os.IsNotExist(err) {
		return err
	}
	if err := os.MkdirAll(directory, 0o777); err != nil {
		return err
	}
	domain, domainSet := os.LookupEnv("HOMELAB_APP_EXTERNAL_DOMAIN")
	ip, ipSet := os.LookupEnv("HOMELAB_APP_EXTERNAL_IP")
	if !domainSet || !ipSet {
		return fmt.Errorf("HOMELAB_APP_EXTERNAL_DOMAIN or HOMELAB_APP_EXTERNAL_IP is unset")
	}
	san := "SAN=DNS:" + domain + ",DNS:unifi,IP:" + ip
	if err := runCommand(directory, "keytool",
		"-genkeypair", "-alias", "unifi", "-keyalg", "RSA", "-keysize", "2048",
		"-dname", "CN="+domain+", OU=Homelab, O=Homelab, L=Bratislava, S=SK, C=SK",
		"-ext", san, "-keystore", "./keystore", "-storepass", "aircontrolenterprise",
	); err != nil {
		return err
	}
	if err := runCommand(directory, "keytool",
		"-certreq", "-alias", "unifi", "-ext", san, "-keystore", "./keystore",
		"-storepass", "aircontrolenterprise", "-file", "./unifi.req",
	); err != nil {
		return err
	}

	if err := runCommand(directory, "openssl", "genrsa", "-out", "./ca.key", "4096"); err != nil {
		return err
	}
	if err := runCommand(directory, "openssl",
		"req", "-x509", "-new", "-nodes", "-key", "./ca.key", "-sha256", "-days", "3651",
		"-subj", "/C=SK/ST=SK/L=Bratislava/O=Homelab/OU=Homelab/CN=Homelab", "-out", "./ca.pem",
	); err != nil {
		return err
	}

	ext := "subjectAltName = DNS:" + domain + ", DNS:unifi, IP:" + ip + "\n"
	if err := os.WriteFile(filepath.Join(directory, "extfile.cnf"), []byte(ext), 0o666); err != nil {
		return err
	}
	if err := runCommand(directory, "openssl",
		"x509", "-req", "-in", "./unifi.req", "-CA", "./ca.pem", "-CAkey", "./ca.key",
		"-CAcreateserial", "-out", "./unifi.crt", "-days", "3650", "-sha256", "-extfile", "./extfile.cnf",
	); err != nil {
		return err
	}

	if err := runCommand(directory, "keytool", "-import", "-noprompt", "-alias", "ca", "-file", "./ca.pem", "-keystore", "./keystore", "-storepass", "aircontrolenterprise"); err != nil {
		return err
	}
	if err := runCommand(directory, "keytool", "-import", "-noprompt", "-alias", "unifi", "-file", "./unifi.crt", "-keystore", "./keystore", "-storepass", "aircontrolenterprise"); err != nil {
		return err
	}
	return files.CopyFile(filepath.Join(directory, "keystore"), "/config/data/keystore")
}

func run() error {
	// MONGO_HEALTHCHECK_PASSWORD="$(cat "${FILE__MONGO_PASS}")"
	// export MONGO_HEALTHCHECK_PASSWORD
	// log INFO 'Waiting for MongoDB'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "mongodb://${MONGO_HOST}:${MONGO_PORT}/${MONGO_DBNAME}", username: "${MONGO_USER}", password: "${MONGO_HEALTHCHECK_PASSWORD}", mongoAuthSource: "${MONGO_AUTHSOURCE}", tlsServerCACert: "/homelab/certs/mongodb-server/ca.crt", tlsClientCert: "/homelab/certs/mongodb-client/unifi/client.crt", tlsClientKey: "/homelab/certs/mongodb-client/unifi/client.key"}'; then
	//     log ERROR 'MongoDB did not become available'
	//     exit 1
	// fi
	passwordFile, ok := os.LookupEnv("FILE__MONGO_PASS")
	if !ok {
		return fmt.Errorf("FILE__MONGO_PASS is unset")
	}
	password, err := os.ReadFile(passwordFile)
	if err != nil {
		return err
	}
	if err := os.Setenv("MONGO_HEALTHCHECK_PASSWORD", strings.TrimRight(string(password), "\n")); err != nil {
		return err
	}
	logging.Info("Waiting for MongoDB")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	err = healthcheck.Until(ctx, time.Second, true, `{url: "mongodb://${MONGO_HOST}:${MONGO_PORT}/${MONGO_DBNAME}", username: "${MONGO_USER}", password: "${MONGO_HEALTHCHECK_PASSWORD}", mongoAuthSource: "${MONGO_AUTHSOURCE}", tlsServerCACert: "/homelab/certs/mongodb-server/ca.crt", tlsClientCert: "/homelab/certs/mongodb-client/unifi/client.crt", tlsClientKey: "/homelab/certs/mongodb-client/unifi/client.key"}`)
	cancel()
	if err != nil {
		return fmt.Errorf("MongoDB did not become available")
	}

	// unset MONGO_HEALTHCHECK_PASSWORD
	// log INFO 'MongoDB is available'
	if err := os.Unsetenv("MONGO_HEALTHCHECK_PASSWORD"); err != nil {
		return err
	}
	logging.Info("MongoDB is available")

	// mkdir -p '/run/mongodb-tls'
	// chmod 0755 '/run/mongodb-tls'
	// java_bin="$(readlink -f "$(command -v java)")"
	// cp "$(dirname "${java_bin}")/../lib/security/cacerts" '/run/mongodb-tls/truststore'
	// chmod 0644 '/run/mongodb-tls/truststore'
	// keytool -importcert -noprompt -alias homelab-mongodb -file '/homelab/certs/mongodb-server/ca.crt' \
	//     -keystore '/run/mongodb-tls/truststore' -storepass changeit
	if err := os.MkdirAll("/run/mongodb-tls", 0o777); err != nil {
		return err
	}
	if err := os.Chmod("/run/mongodb-tls", 0o755); err != nil {
		return err
	}
	java, err := exec.LookPath("java")
	if err != nil {
		return err
	}
	java, err = filepath.Abs(java)
	if err != nil {
		return err
	}
	java, err = filepath.EvalSymlinks(java)
	if err != nil {
		return err
	}
	if err := files.CopyFile(filepath.Join(filepath.Dir(java), "../lib/security/cacerts"), "/run/mongodb-tls/truststore"); err != nil {
		return err
	}
	if err := os.Chmod("/run/mongodb-tls/truststore", 0o644); err != nil {
		return err
	}
	if err := runCommand("", "keytool", "-importcert", "-noprompt", "-alias", "homelab-mongodb", "-file", "/homelab/certs/mongodb-server/ca.crt", "-keystore", "/run/mongodb-tls/truststore", "-storepass", "changeit"); err != nil {
		return err
	}

	// JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Djavax.net.ssl.trustStore=/run/mongodb-tls/truststore -Djavax.net.ssl.trustStorePassword=changeit -Djavax.net.ssl.keyStore=/homelab/certs/mongodb-client/unifi/client.p12 -Djavax.net.ssl.keyStoreType=PKCS12 -Djavax.net.ssl.keyStorePassword=${MTLS_PASSPHRASE}"
	// export JAVA_TOOL_OPTIONS
	passphrase, ok := os.LookupEnv("MTLS_PASSPHRASE")
	if !ok {
		return fmt.Errorf("MTLS_PASSPHRASE is unset")
	}
	options := os.Getenv("JAVA_TOOL_OPTIONS") + " -Djavax.net.ssl.trustStore=/run/mongodb-tls/truststore -Djavax.net.ssl.trustStorePassword=changeit -Djavax.net.ssl.keyStore=/homelab/certs/mongodb-client/unifi/client.p12 -Djavax.net.ssl.keyStoreType=PKCS12 -Djavax.net.ssl.keyStorePassword=" + passphrase
	if err := os.Setenv("JAVA_TOOL_OPTIONS", options); err != nil {
		return err
	}

	// properties_file='/config/data/system.properties'
	// if [ -f "${properties_file}" ]; then
	//     properties_tmp="$(mktemp)"
	//     sed -E '
	//         /^(db|statdb)\.mongo\.uri=/ {
	//             s~([?&])tls\\?=(true|false)~\1tls\\=true~g
	//             /[?&]tls\\?=true/! {
	//                 /\?/ s~$~\&tls\\=true~
	//                 /\?/! s~$~?tls\\=true~
	//             }
	//         }
	//     ' "${properties_file}" >"${properties_tmp}"
	//     if [ "$(grep -Ec '^(db|statdb)\.mongo\.uri=.*[?&]tls\\?=true([&]|$)' "${properties_tmp}")" -ne 2 ]; then
	//         rm -f "${properties_tmp}"
	//         log ERROR 'Could not enable TLS in both MongoDB URIs'
	//         exit 1
	//     fi
	//     cat "${properties_tmp}" >"${properties_file}"
	//     rm -f "${properties_tmp}"
	// fi
	if err := enableMongoTLS("/config/data/system.properties"); err != nil {
		return err
	}

	// mkdir -p '/defaults'
	// cp -R '/homelab/original/defaults/.' '/defaults'
	if err := files.CopyDirectoryContents("/homelab/original/defaults", "/defaults"); err != nil {
		return err
	}

	// if [ ! -e '/config/data/custom-certificates' ]; then
	//     original_dir="${PWD}"
	//     mkdir -p '/config/data/custom-certificates'
	//     cd '/config/data/custom-certificates'
	//     keytool -genkeypair -alias unifi -keyalg RSA -keysize 2048 -dname "CN=${HOMELAB_APP_EXTERNAL_DOMAIN}, OU=Homelab, O=Homelab, L=Bratislava, S=SK, C=SK" -ext "SAN=DNS:${HOMELAB_APP_EXTERNAL_DOMAIN},DNS:unifi,IP:${HOMELAB_APP_EXTERNAL_IP}" -keystore './keystore' -storepass aircontrolenterprise
	//     keytool -certreq -alias unifi -ext "SAN=DNS:${HOMELAB_APP_EXTERNAL_DOMAIN},DNS:unifi,IP:${HOMELAB_APP_EXTERNAL_IP}" -keystore './keystore' -storepass aircontrolenterprise -file './unifi.req'
	//     openssl genrsa -out './ca.key' 4096
	//     openssl req -x509 -new -nodes -key './ca.key' -sha256 -days 3651 -subj "/C=SK/ST=SK/L=Bratislava/O=Homelab/OU=Homelab/CN=Homelab" -out './ca.pem'
	//     printf '%s\n' "subjectAltName = DNS:${HOMELAB_APP_EXTERNAL_DOMAIN}, DNS:unifi, IP:${HOMELAB_APP_EXTERNAL_IP}" >'./extfile.cnf'
	//     openssl x509 -req -in './unifi.req' -CA './ca.pem' -CAkey './ca.key' -CAcreateserial -out './unifi.crt' -days 3650 -sha256 -extfile './extfile.cnf'
	//     keytool -import -noprompt -alias ca -file './ca.pem' -keystore './keystore' -storepass aircontrolenterprise
	//     keytool -import -noprompt -alias unifi -file './unifi.crt' -keystore './keystore' -storepass aircontrolenterprise
	//     cp './keystore' '../keystore'
	//     cd "${original_dir}"
	// fi
	if err := prepareCertificate(); err != nil {
		return err
	}

	// exec '/init'
	return process.Exec("/init")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
