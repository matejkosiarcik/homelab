package main

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/pem"
	"errors"
	"fmt"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"regexp"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"

	"github.com/alexflint/go-arg"
	"github.com/itchyny/gojq"
)

func TestEndpointArguments(t *testing.T) {
	var args commandArgs
	parser, err := arg.NewParser(arg.Config{}, &args)
	if err != nil {
		t.Fatal(err)
	}
	err = parser.Parse([]string{
		"--endpoint", `{"url":"https://localhost/a","method":"POST","body":"","status":"200,204","insecure":true,"tlsServerCACert":"ca","tlsClientCert":"cert","tlsClientKey":"key","basicAuthUsername":"user","basicAuthPassword":"pass"}`,
		"--endpoint", `{"url":"http://localhost/b","bodyRegex":"ready","noRedirect":true,"maxRedirects":2}`,
		"--endpoint", `{"url":"http://localhost/c","bodyJSON":".healthy"}`,
		"--endpoint", `{"url":"process:///tail","processArgument":"/var/log/app.log"}`,
	})
	if err != nil {
		t.Fatal(err)
	}
	empty := ""
	two := 2
	want := []healthcheckArgs{
		{URL: "https://localhost/a", Method: "POST", Body: &empty, Status: "200,204", Insecure: true, TLSServerCACert: "ca", TLSClientCert: "cert", TLSClientKey: "key", BasicAuthUsername: "user", BasicAuthPassword: "pass"},
		{URL: "http://localhost/b", Method: "GET", BodyRegex: "ready", NoRedirect: true, MaxRedirects: &two},
		{URL: "http://localhost/c", Method: "GET", BodyJSON: ".healthy"},
		{URL: "process:///tail", Method: "GET", ProcessArgument: "/var/log/app.log"},
	}
	if !reflect.DeepEqual(args.Endpoints, want) {
		t.Errorf("endpoints = %#v, want %#v", args.Endpoints, want)
	}
}

func TestYAMLEndpointArguments(t *testing.T) {
	t.Setenv("HEALTHCHECK_TEST_PORT", "8080")
	var args commandArgs
	parser, err := arg.NewParser(arg.Config{}, &args)
	if err != nil {
		t.Fatal(err)
	}
	err = parser.Parse([]string{
		"--endpoint", "url: http://localhost:${HEALTHCHECK_TEST_PORT}/health\nbodyJSON: .healthy == true\nnoRedirect: true\nmaxRedirects: 2\nbasicAuthUsername: USER_ENV\n",
		"--endpoint", `{url: 'file:///status', body: ""}`,
		"--endpoint", `{"url":"http://localhost/json","status":"200"}`,
	})
	if err != nil {
		t.Fatal(err)
	}
	empty := ""
	two := 2
	want := []healthcheckArgs{
		{URL: "http://localhost:8080/health", Method: "GET", BodyJSON: ".healthy == true", NoRedirect: true, MaxRedirects: &two, BasicAuthUsername: "USER_ENV"},
		{URL: "file:///status", Method: "GET", Body: &empty},
		{URL: "http://localhost/json", Method: "GET", Status: "200"},
	}
	if !reflect.DeepEqual(args.Endpoints, want) {
		t.Errorf("endpoints = %#v, want %#v", args.Endpoints, want)
	}
}

func TestInvalidYAMLEndpointArguments(t *testing.T) {
	for _, input := range []string{
		"url: http://localhost\nunknown: value",
		"url: http://localhost\ninsecure: definitely",
		"url: http://localhost\nurl: http://localhost/other",
		"url: http://localhost\n---\nurl: http://localhost/other",
		"- url: http://localhost",
		"url: [",
	} {
		endpoint := healthcheckArgs{URL: "unchanged"}
		if err := endpoint.UnmarshalText([]byte(input)); err == nil {
			t.Errorf("UnmarshalText(%q) succeeded, want error", input)
		}
		if endpoint.URL != "unchanged" {
			t.Errorf("UnmarshalText(%q) modified endpoint on error", input)
		}
	}
}

func TestEndpointURLEnvironmentExpansion(t *testing.T) {
	t.Setenv("HEALTHCHECK_TEST_HOST", "localhost")
	t.Setenv("HEALTHCHECK_TEST_PORT", "8443")
	t.Setenv("HEALTHCHECK_TEST_EMPTY", "")
	t.Setenv("HEALTHCHECK_TEST_NESTED", "${HEALTHCHECK_TEST_HOST}")
	t.Setenv("HEALTHCHECK_TEST_MISSING_79381", "")
	if err := os.Unsetenv("HEALTHCHECK_TEST_MISSING_79381"); err != nil {
		t.Fatal(err)
	}

	for _, test := range []struct {
		name    string
		input   string
		want    string
		wantErr string
	}{
		{name: "multiple variables", input: `{"url":"https://${HEALTHCHECK_TEST_HOST}:${HEALTHCHECK_TEST_PORT}/${HEALTHCHECK_TEST_HOST}","body":"${HEALTHCHECK_TEST_HOST}"}`, want: "https://localhost:8443/localhost"},
		{name: "default for missing", input: `{"url":"https://localhost:${HEALTHCHECK_TEST_MISSING_79381:-8043}"}`, want: "https://localhost:8043"},
		{name: "default for empty", input: `{"url":"https://localhost:${HEALTHCHECK_TEST_EMPTY:-8043}"}`, want: "https://localhost:8043"},
		{name: "set overrides default", input: `{"url":"https://localhost:${HEALTHCHECK_TEST_PORT:-8043}"}`, want: "https://localhost:8443"},
		{name: "no recursive expansion", input: `{"url":"https://localhost/${HEALTHCHECK_TEST_NESTED}"}`, want: "https://localhost/${HEALTHCHECK_TEST_HOST}"},
		{name: "unbraced is literal", input: `{"url":"https://localhost/$HEALTHCHECK_TEST_HOST"}`, want: "https://localhost/$HEALTHCHECK_TEST_HOST"},
		{name: "missing variable", input: `{"url":"https://${HEALTHCHECK_TEST_MISSING_79381}"}`, wantErr: "HEALTHCHECK_TEST_MISSING_79381"},
		{name: "empty URL", input: `{"url":"${HEALTHCHECK_TEST_EMPTY}"}`, wantErr: "empty after environment expansion"},
	} {
		t.Run(test.name, func(t *testing.T) {
			var endpoint healthcheckArgs
			err := endpoint.UnmarshalText([]byte(test.input))
			if test.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), test.wantErr) {
					t.Errorf("error = %v, want %q", err, test.wantErr)
				}
				return
			}
			if err != nil || endpoint.URL != test.want {
				t.Fatalf("URL = %q, error = %v; want %q", endpoint.URL, err, test.want)
			}
			if endpoint.Body != nil && *endpoint.Body != "${HEALTHCHECK_TEST_HOST}" {
				t.Errorf("body was expanded: %q", *endpoint.Body)
			}
		})
	}
}

func TestInvalidEndpointArguments(t *testing.T) {
	for _, argv := range [][]string{
		{},
		{"--url", "http://localhost"},
		{"--endpoint", `null`},
		{"--endpoint", `{}`},
		{"--endpoint", `{"url":"http://localhost","in secure":true}`},
		{"--endpoint", `{"url":"http://localhost"} {}`},
		{"--endpoint", `{"url":"http://localhost","insecure":"true"}`},
	} {
		var args commandArgs
		parser, err := arg.NewParser(arg.Config{}, &args)
		if err != nil {
			t.Fatal(err)
		}
		if err := parser.Parse(argv); err == nil {
			t.Errorf("Parse(%q) succeeded, want error", argv)
		}
	}
}

func TestCommandEndpoint(t *testing.T) {
	t.Setenv("HEALTHCHECK_COMMAND_ARG", `a value with 'quotes' and "double quotes"`)
	t.Setenv("HEALTHCHECK_MISSING_782663", "")
	if err := os.Unsetenv("HEALTHCHECK_MISSING_782663"); err != nil {
		t.Fatal(err)
	}
	executable, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	base := strconv.Quote(executable) + " -test.run=^TestCommandHelper$ -- "
	for _, test := range []struct {
		name    string
		command string
		timeout string
		wantErr string
	}{
		{name: "arguments and quoting", command: base + `success 'hello world' "" escaped\ value 'literal%#'`, wantErr: ""},
		{name: "environment is one argument", command: base + `success-env ${HEALTHCHECK_COMMAND_ARG}`},
		{name: "missing environment", command: base + `success-env ${HEALTHCHECK_MISSING_782663}`, wantErr: "HEALTHCHECK_MISSING_782663"},
		{name: "nonzero exit", command: base + "failure", wantErr: "exit status"},
		{name: "timeout", command: base + "sleep", timeout: "100ms", wantErr: "timed out"},
		{name: "custom timeout", command: base + "success 'hello world' \"\" escaped\\ value 'literal%#'", timeout: "10s"},
		{name: "invalid timeout", command: base + "failure", timeout: "invalid", wantErr: "invalid timeout"},
		{name: "zero timeout", command: base + "failure", timeout: "0s", wantErr: "invalid timeout"},
		{name: "missing executable", command: "/no/such/healthcheck-command", wantErr: "command failed"},
		{name: "empty command", command: "  ", wantErr: "executable"},
		{name: "unfinished quote", command: `echo 'unfinished`, wantErr: "unfinished"},
		{name: "unfinished escape", command: `echo unfinished\`, wantErr: "unfinished"},
	} {
		t.Run(test.name, func(t *testing.T) {
			var endpoint healthcheckArgs
			config := fmt.Sprintf(`{"url":%s,"timeout":%s}`, strconv.Quote("cmd://"+test.command), strconv.Quote(test.timeout))
			if err := endpoint.UnmarshalText([]byte(config)); err != nil {
				t.Fatal(err)
			}
			err := checkEndpoint(endpoint)
			if test.wantErr == "" && err != nil {
				t.Fatalf("checkEndpoint() error = %v", err)
			}
			if test.wantErr != "" && (err == nil || !strings.Contains(err.Error(), test.wantErr)) {
				t.Fatalf("checkEndpoint() error = %v, want %q", err, test.wantErr)
			}
		})
	}
}

func TestCommandPreservesShellArguments(t *testing.T) {
	for _, test := range []struct {
		command string
		want    []string
	}{
		{
			command: `/bin/sh -c 'pg_isready -U $POSTGRES_USER -d $POSTGRES_DB || exit 1'`,
			want:    []string{"/bin/sh", "-c", "pg_isready -U $POSTGRES_USER -d $POSTGRES_DB || exit 1"},
		},
		{
			command: `/bin/sh -c 'python3 /usr/src/app/docker-health-check.py --host http://localhost || exit 1'`,
			want:    []string{"/bin/sh", "-c", "python3 /usr/src/app/docker-health-check.py --host http://localhost || exit 1"},
		},
	} {
		got, err := splitCommand(test.command)
		if err != nil || !reflect.DeepEqual(got, test.want) {
			t.Errorf("splitCommand(%q) = %q, %v; want %q", test.command, got, err, test.want)
		}
	}
}

func TestEndpointTimeout(t *testing.T) {
	for _, endpoint := range []string{"cmd://true", "file:///missing", "http://localhost", "tcp://localhost:80", "tcpl://:80", "udpl://:80", "process:///missing"} {
		for _, timeout := range []string{"invalid", "0s", "-1s"} {
			if err := checkEndpoint(healthcheckArgs{URL: endpoint, Timeout: timeout}); err == nil || !strings.Contains(err.Error(), "invalid timeout") {
				t.Errorf("checkEndpoint(%q, %q) error = %v, want invalid timeout", endpoint, timeout, err)
			}
		}
	}

	t.Run("HTTP", func(t *testing.T) {
		server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
			select {
			case <-time.After(100 * time.Millisecond):
				writer.WriteHeader(http.StatusNoContent)
			case <-request.Context().Done():
			}
		}))
		defer server.Close()
		if err := checkEndpoint(healthcheckArgs{URL: server.URL, Timeout: "20ms"}); err == nil || !strings.Contains(err.Error(), "timed out") {
			t.Fatalf("slow HTTP check error = %v, want timeout", err)
		}
		if err := checkEndpoint(healthcheckArgs{URL: server.URL, Timeout: "2s"}); err != nil {
			t.Fatalf("HTTP check with longer timeout: %v", err)
		}
	})

	t.Run("TCP TLS handshake", func(t *testing.T) {
		listener, err := net.Listen("tcp4", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = listener.Close() }()
		finished := make(chan struct{})
		go func() {
			defer close(finished)
			connection, err := listener.Accept()
			if err == nil {
				defer func() { _ = connection.Close() }()
				<-time.After(200 * time.Millisecond)
			}
		}()
		err = checkEndpoint(healthcheckArgs{URL: "tcp://" + listener.Addr().String(), Insecure: true, Timeout: "20ms"})
		if err == nil || !strings.Contains(err.Error(), "timed out") {
			t.Errorf("slow TCP TLS check error = %v, want timeout", err)
		}
		<-finished
	})

	t.Run("file", func(t *testing.T) {
		path := filepath.Join(t.TempDir(), "fifo")
		if err := syscall.Mkfifo(path, 0o600); err != nil {
			t.Fatal(err)
		}
		body := "ready"
		err := checkEndpoint(healthcheckArgs{URL: "file://" + path, Body: &body, Timeout: "100ms"})
		// Release the reader after the check times out.
		fd, openErr := syscall.Open(path, syscall.O_WRONLY|syscall.O_NONBLOCK, 0)
		if openErr == nil {
			_ = syscall.Close(fd)
		}
		if err == nil || !strings.Contains(err.Error(), "timed out") {
			t.Errorf("blocked file check error = %v, want timeout", err)
		}
	})
}

func TestCommandHelper(t *testing.T) {
	for i, arg := range os.Args {
		if arg != "--" {
			continue
		}
		if reflect.DeepEqual(os.Args[i+1:], []string{"success", "hello world", "", "escaped value", "literal%#"}) {
			os.Exit(0)
		}
		if reflect.DeepEqual(os.Args[i+1:], []string{"success-env", os.Getenv("HEALTHCHECK_COMMAND_ARG")}) {
			os.Exit(0)
		}
		if reflect.DeepEqual(os.Args[i+1:], []string{"sleep"}) {
			time.Sleep(3 * checkTimeout)
			os.Exit(0)
		}
		os.Exit(1)
	}
}

func TestHealthcheckExitCode(t *testing.T) {
	executable, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	logFile := filepath.Join(t.TempDir(), "healthcheck.log")
	for _, test := range []struct {
		name     string
		endpoint string
		args     []string
		logFile  string
		want     int
	}{
		{name: "success", endpoint: `{url: "cmd://sh -c 'exit 0'"}`, want: 0},
		{name: "exit 1", endpoint: `{url: "cmd://sh -c 'exit 1'"}`, want: 1},
		{name: "exit 2", endpoint: `{url: "cmd://sh -c 'exit 2'"}`, want: 1},
		{name: "exit 42", endpoint: `{url: "cmd://sh -c 'exit 42'"}`, want: 1},
		{name: "exit 127", endpoint: `{url: "cmd://sh -c 'exit 127'"}`, want: 1},
		{name: "signal", endpoint: `{url: "cmd://sh -c 'kill -TERM $$'"}`, want: 1},
		{name: "missing command", endpoint: `{url: 'cmd:///no/such/healthcheck-command'}`, want: 1},
		{name: "invalid endpoint", endpoint: `{url: 'unknown://endpoint'}`, want: 1},
		{name: "invalid timeout", endpoint: `{url: 'cmd://true', timeout: 'invalid'}`, want: 1},
		{name: "timeout", endpoint: `{url: "cmd://sh -c 'exec sleep 10'", timeout: '100ms'}`, want: 1},
		{name: "invalid arguments", args: []string{"--unknown"}, want: 1},
		{name: "mixed endpoints", args: []string{"--endpoint", `{url: 'cmd://true'}`, "--endpoint", `{url: 'cmd://false'}`}, want: 1},
		{name: "log file unavailable", endpoint: `{url: 'cmd://true'}`, logFile: filepath.Join(t.TempDir(), "missing", "log"), want: 1},
	} {
		t.Run(test.name, func(t *testing.T) {
			arguments := test.args
			if arguments == nil {
				arguments = []string{"--endpoint", test.endpoint}
			}
			processLog := logFile
			if test.logFile != "" {
				processLog = test.logFile
			}
			cmd := exec.Command(executable, append([]string{"-test.run=^TestHealthcheckProcessHelper$", "--"}, arguments...)...)
			cmd.Env = append(os.Environ(), "HEALTHCHECK_PROCESS_TEST=1", "HEALTHCHECK_PROCESS_LOG="+processLog)
			output, err := cmd.CombinedOutput()
			status := 0
			if err != nil {
				var exitErr *exec.ExitError
				if !errors.As(err, &exitErr) {
					t.Fatalf("running healthcheck: %v", err)
				}
				status = exitErr.ExitCode()
			}
			if status != test.want {
				t.Errorf("healthcheck exit code = %d, want %d; output: %s", status, test.want, output)
			}
		})
	}
}

func TestHealthcheckProcessHelper(t *testing.T) {
	if os.Getenv("HEALTHCHECK_PROCESS_TEST") != "1" {
		return
	}
	for i, arg := range os.Args {
		if arg == "--" {
			healthcheckLogFile = os.Getenv("HEALTHCHECK_PROCESS_LOG")
			os.Args = append([]string{"healthcheck"}, os.Args[i+1:]...)
			main()
			return
		}
	}
	t.Fatal("missing healthcheck arguments")
}

func TestCheckEndpointsConcurrentAndIndependent(t *testing.T) {
	arrived := make(chan struct{}, 2)
	release := make(chan struct{})
	handler := http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		arrived <- struct{}{}
		<-release
		if request.URL.Path == "/bad" {
			writer.WriteHeader(http.StatusServiceUnavailable)
			return
		}
		if _, err := writer.Write([]byte("ready")); err != nil {
			t.Errorf("writer.Write() error = %v", err)
		}
	})
	server := httptest.NewServer(handler)
	defer server.Close()
	tlsServer := httptest.NewTLSServer(handler)
	defer tlsServer.Close()
	body := "ready"
	results := make(chan []error, 1)
	go func() {
		results <- checkEndpoints([]healthcheckArgs{
			{URL: server.URL + "/good", Body: &body},
			{URL: tlsServer.URL + "/bad", Insecure: true},
		})
	}()
	for range 2 {
		select {
		case <-arrived:
		case <-time.After(time.Second):
			close(release)
			t.Fatal("checks did not run concurrently")
		}
	}
	close(release)
	errs := <-results
	if errs[0] != nil || errs[1] == nil {
		t.Errorf("checkEndpoints() = %v, want success then failure", errs)
	}
}

func TestFindProcess(t *testing.T) {
	procDir := t.TempDir()
	for pid, cmdline := range map[string]string{
		strconv.Itoa(os.Getpid() + 1): "/usr/bin/inotifywait\x00--monitor\x00/path\x00",
		strconv.Itoa(os.Getpid() + 2): "/usr/bin/samba_statusd\x00",
		strconv.Itoa(os.Getpid() + 3): "",
		"not-a-pid":                   "/usr/bin/ignored\x00",
	} {
		dir := filepath.Join(procDir, pid)
		if err := os.Mkdir(dir, 0o700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(dir, "cmdline"), []byte(cmdline), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	for _, name := range []string{"inotifywait", "samba_statusd"} {
		if err := findProcess(procDir, name, ""); err != nil {
			t.Errorf("findProcess(%q): %v", name, err)
		}
	}
	for _, name := range []string{"inotify", "ignored", "missing"} {
		if err := findProcess(procDir, name, ""); err == nil {
			t.Errorf("findProcess(%q) succeeded for a missing process", name)
		}
	}
	if err := findProcess(procDir, "inotifywait", "/path"); err != nil {
		t.Errorf("process argument was not found: %v", err)
	}
	if err := findProcess(procDir, "inotifywait", "/other"); err == nil {
		t.Error("a different process argument must not match")
	}
}

func TestFindProcessIgnoresSelf(t *testing.T) {
	procDir := t.TempDir()
	writeProcess := func(pid int, cmdline string) {
		t.Helper()
		dir := filepath.Join(procDir, strconv.Itoa(pid))
		if err := os.Mkdir(dir, 0o700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(dir, "cmdline"), []byte(cmdline), 0o600); err != nil {
			t.Fatal(err)
		}
	}

	writeProcess(os.Getpid(), "/usr/bin/healthcheck\x00self-argument\x00")
	if err := findProcess(procDir, "healthcheck", ""); err == nil {
		t.Error("healthcheck must not match itself")
	}
	if err := findProcess(procDir, "healthcheck", "self-argument"); err == nil {
		t.Error("healthcheck must not match itself by argument")
	}

	writeProcess(os.Getpid()+1, "/usr/bin/healthcheck\x00other-argument\x00")
	if err := findProcess(procDir, "healthcheck", "other-argument"); err != nil {
		t.Errorf("another matching process must be detected: %v", err)
	}
	if err := findProcess(procDir, "healthcheck", "self-argument"); err == nil {
		t.Error("another process must not make the healthcheck's own argument match")
	}
}

func TestFindListener(t *testing.T) {
	procNetDir := t.TempDir()
	for name, contents := range map[string]string{
		"tcp":  "sl local_address rem_address st\n0: 0100007F:1A85 00000000:0000 0A\n1: 0100007F:2328 00000000:0000 01\n",
		"tcp6": "sl local_address rem_address st\n0: 00000000000000000000000000000000:20FB 00000000000000000000000000000000:0000 0A\n",
		"udp":  "sl local_address rem_address st\n0: 00000000:0035 00000000:0000 07\n1: 0100007F:2328 0100007F:0035 01\n",
		"udp6": "sl local_address rem_address st\n0: 00000000000000000000000000000000:0D96 00000000000000000000000000000000:0000 07\n",
	} {
		if err := os.WriteFile(filepath.Join(procNetDir, name), []byte(contents), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	for _, test := range []struct {
		protocol string
		port     int
	}{{"tcp", 6789}, {"tcp", 8443}, {"udp", 53}, {"udp", 3478}} {
		if err := findListener(procNetDir, test.protocol, test.port); err != nil {
			t.Errorf("findListener(%s, %d): %v", test.protocol, test.port, err)
		}
	}
	for _, protocol := range []string{"tcp", "udp"} {
		if err := findListener(procNetDir, protocol, 9000); err == nil {
			t.Errorf("an established %s connection must not count as a listener", protocol)
		}
		if err := findListener(procNetDir, protocol, 9999); err == nil {
			t.Errorf("a missing %s port must not count as a listener", protocol)
		}
		if err := findListener(t.TempDir(), protocol, 53); err == nil {
			t.Errorf("missing %s socket tables must fail", protocol)
		}
	}
}

func TestCheckListenerURLValidation(t *testing.T) {
	for _, test := range []struct {
		protocol string
		url      string
	}{
		{"tcp", "tcpl://localhost:53"},
		{"tcp", "tcpl://:53/path"},
		{"tcp", "tcpl://:0"},
		{"udp", "udpl://localhost:53"},
		{"udp", "udpl://:53?query=1"},
		{"udp", "udpl://:65536"},
	} {
		if err := checkListener(healthcheckArgs{URL: test.url}, test.protocol); err == nil {
			t.Errorf("checkListener(%q) must reject an invalid URL", test.url)
		}
	}
}

func TestValidateNetworkHost(t *testing.T) {
	for _, test := range []struct {
		host string
		want bool
	}{
		{"localhost", true}, {"LOCALHOST", true}, {"127.0.0.1", true}, {"::1", true},
		{"10.0.0.0", true}, {"10.255.255.255", true}, {"172.16.0.0", true},
		{"172.31.255.255", true}, {"192.168.0.0", true}, {"192.168.255.255", true},
		{"app.matejhome.com", true}, {"nested.app.MATEJHOME.COM.", true},
		{"app-wayvnc", true}, {"APP-WAYVNC", true},
		{"", false}, {"localhost.example.com", false}, {"127.0.0.2", false},
		{"127.0.0.3", false}, {"0.0.0.0", false}, {"169.254.1.1", false},
		{"172.15.255.255", false}, {"172.32.0.0", false}, {"192.169.0.1", false},
		{"8.8.8.8", false}, {"::", false}, {"::2", false}, {"fd00::1", false},
		{"::ffff:10.0.0.1", false}, {"matejhome.com", false},
		{"matejhome.com.evil.example", false}, {"evilmatejhome.com", false},
		{".matejhome.com", false}, {"bad..matejhome.com", false},
		{"-bad.matejhome.com", false}, {"bad_.matejhome.com", false},
	} {
		t.Run(test.host, func(t *testing.T) {
			if err := validateNetworkHost(test.host); (err == nil) != test.want {
				t.Errorf("validateNetworkHost(%q) error = %v, want allowed %t", test.host, err, test.want)
			}
		})
	}
}

func TestSingleLabelResolution(t *testing.T) {
	for _, test := range []struct {
		name      string
		addresses []netip.Addr
		want      []netip.Addr
		wantError bool
	}{
		{name: "private address", addresses: []netip.Addr{netip.MustParseAddr("172.18.0.2")}, want: []netip.Addr{netip.MustParseAddr("172.18.0.2")}},
		{name: "mixed addresses", addresses: []netip.Addr{netip.MustParseAddr("8.8.8.8"), netip.MustParseAddr("127.0.0.1"), netip.MustParseAddr("::1")}, want: []netip.Addr{netip.MustParseAddr("127.0.0.1"), netip.MustParseAddr("::1")}},
		{name: "public only", addresses: []netip.Addr{netip.MustParseAddr("8.8.8.8")}, wantError: true},
		{name: "no addresses", wantError: true},
	} {
		t.Run(test.name, func(t *testing.T) {
			lookup := func(_ context.Context, network, host string) ([]netip.Addr, error) {
				if network != "ip" || host != "app-wayvnc" {
					t.Fatalf("unexpected lookup: %s %s", network, host)
				}
				return test.addresses, nil
			}
			got, err := resolveLocalHost(context.Background(), "app-wayvnc", lookup)
			if (err != nil) != test.wantError || !reflect.DeepEqual(got, test.want) {
				t.Fatalf("addresses = %v, error = %v; want %v, error %t", got, err, test.want, test.wantError)
			}
		})
	}
}

func TestSingleLabelDialUsesOnlyResolvedLocalAddress(t *testing.T) {
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Skipf("loopback listener unavailable: %v", err)
	}
	t.Cleanup(func() { _ = listener.Close() })
	lookup := func(_ context.Context, _, _ string) ([]netip.Addr, error) {
		return []netip.Addr{netip.MustParseAddr("8.8.8.8"), netip.MustParseAddr("127.0.0.1")}, nil
	}
	port := strconv.Itoa(listener.Addr().(*net.TCPAddr).Port)
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	connection, err := dialAllowedContextWithResolver(ctx, "tcp", net.JoinHostPort("app-wayvnc", port), lookup)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = connection.Close() })
	if got := connection.RemoteAddr().(*net.TCPAddr).IP.String(); got != "127.0.0.1" {
		t.Fatalf("connected to %s, want 127.0.0.1", got)
	}
}

func TestDisallowedDomainDoesNotResolve(t *testing.T) {
	lookup := func(_ context.Context, _, host string) ([]netip.Addr, error) {
		t.Fatalf("unexpected DNS lookup for %q", host)
		return nil, nil
	}
	_, err := dialAllowedContextWithResolver(context.Background(), "tcp", "example.com:80", lookup)
	if err == nil || !strings.Contains(err.Error(), "not allowed") {
		t.Fatalf("expected hostname rejection, got %v", err)
	}
}

func TestNetworkChecksRejectDisallowedHosts(t *testing.T) {
	for _, endpoint := range []string{
		"http://8.8.8.8/", "https://example.com/", "tcp://8.8.8.8:53", "tcp://[fd00::1]:53",
	} {
		if err := checkEndpoint(healthcheckArgs{URL: endpoint}); err == nil || !strings.Contains(err.Error(), "not allowed") {
			t.Errorf("checkEndpoint(%q) error = %v, want host rejection", endpoint, err)
		}
	}
}

func TestLocalhostConnectsToLoopback(t *testing.T) {
	for _, test := range []struct {
		network string
		address string
	}{
		{"tcp4", "127.0.0.1:0"},
		{"tcp6", "[::1]:0"},
	} {
		t.Run(test.network, func(t *testing.T) {
			listener, err := net.Listen(test.network, test.address)
			if err != nil {
				t.Skipf("loopback listener unavailable: %v", err)
			}
			t.Cleanup(func() { _ = listener.Close() })
			accepted := make(chan error, 1)
			go func() {
				connection, err := listener.Accept()
				if err == nil {
					_ = connection.Close()
				}
				accepted <- err
			}()
			port := strconv.Itoa(listener.Addr().(*net.TCPAddr).Port)
			if err := checkTCP(context.Background(), healthcheckArgs{URL: "tcp://localhost:" + port}); err != nil {
				t.Fatalf("connecting to %s through localhost: %v", test.address, err)
			}
			select {
			case err := <-accepted:
				if err != nil {
					t.Fatal(err)
				}
			case <-time.After(time.Second):
				t.Fatal("localhost did not connect to the expected loopback listener")
			}
		})
	}
}

func TestCheckHTTPRejectsDisallowedRedirect(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		target := "https://example.com/"
		if request.URL.Path == "/ip" {
			target = "http://8.8.8.8/"
		}
		http.Redirect(writer, request, target, http.StatusFound)
	}))
	t.Cleanup(server.Close)
	_, port, err := net.SplitHostPort(server.Listener.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	localURL := "http://localhost:" + port
	for _, path := range []string{"/ip", "/domain"} {
		if err := checkHTTP(context.Background(), healthcheckArgs{URL: localURL + path}); err == nil || !strings.Contains(err.Error(), "not allowed") {
			t.Errorf("redirect from localhost to a disallowed host must fail, got %v", err)
		}
	}
	if err := checkHTTP(context.Background(), healthcheckArgs{URL: localURL + "/domain", NoRedirect: true}); err == nil || !strings.Contains(err.Error(), "not allowed") {
		t.Errorf("an external redirect must be rejected even when noRedirect is enabled, got %v", err)
	}
}

func TestCheckHTTPMaxRedirects(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		remaining, err := strconv.Atoi(request.URL.Query().Get("remaining"))
		if err != nil {
			t.Errorf("invalid redirect count: %v", err)
			writer.WriteHeader(http.StatusInternalServerError)
			return
		}
		if remaining > 0 {
			http.Redirect(writer, request, "/?remaining="+strconv.Itoa(remaining-1), http.StatusFound)
			return
		}
		writer.WriteHeader(http.StatusOK)
	}))
	t.Cleanup(server.Close)
	zero, one, two, negative := 0, 1, 2, -1
	for _, test := range []struct {
		name       string
		redirects  int
		max        *int
		noRedirect bool
		wantError  string
	}{
		{"no redirects with zero limit", 0, &zero, false, ""},
		{"zero limit rejects redirect", 1, &zero, false, "maximum of 0 redirects"},
		{"one redirect allowed", 1, &one, false, ""},
		{"one limit rejects two redirects", 2, &one, false, "maximum of 1 redirects"},
		{"two redirects allowed", 2, &two, false, ""},
		{"default allows ten redirects", 10, nil, false, ""},
		{"default rejects eleven redirects", 11, nil, false, "maximum of 10 redirects"},
		{"noRedirect returns original response", 1, &zero, true, ""},
		{"negative limit rejected", 0, &negative, false, "maxRedirects must not be negative"},
	} {
		t.Run(test.name, func(t *testing.T) {
			err := checkHTTP(context.Background(), healthcheckArgs{
				URL:          server.URL + "/?remaining=" + strconv.Itoa(test.redirects),
				MaxRedirects: test.max,
				NoRedirect:   test.noRedirect,
			})
			if test.wantError == "" && err != nil {
				t.Errorf("unexpected error: %v", err)
			} else if test.wantError != "" && (err == nil || !strings.Contains(err.Error(), test.wantError)) {
				t.Errorf("error = %v, want %q", err, test.wantError)
			}
		})
	}
}

func TestCheckHTTP(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		username, password, ok := request.BasicAuth()
		if !ok || username != "healthcheck" || password != "password" {
			writer.WriteHeader(http.StatusUnauthorized)
			return
		}

		writer.Header().Set("Content-Type", "application/json")
		if _, writeErr := writer.Write([]byte(`{"healthy":true}`)); writeErr != nil {
			t.Errorf("writer.Write() error = %v", writeErr)
		}
	}))
	t.Cleanup(server.Close)

	err := checkHTTP(context.Background(), healthcheckArgs{
		URL:               server.URL,
		BasicAuthUsername: "healthcheck",
		BasicAuthPassword: "password",
		BodyJSON:          ".healthy == true",
	})
	if err != nil {
		t.Errorf("checkHTTP() error = %v", err)
	}
}

func TestCheckHTTPRedirects(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		if request.URL.Path == "/redirect" {
			http.Redirect(writer, request, "/ready", http.StatusFound)
			return
		}
		writer.WriteHeader(http.StatusNoContent)
	}))
	t.Cleanup(server.Close)

	if err := checkHTTP(context.Background(), healthcheckArgs{URL: server.URL + "/redirect", Status: "204"}); err != nil {
		t.Errorf("default redirect handling: %v", err)
	}
	if err := checkHTTP(context.Background(), healthcheckArgs{URL: server.URL + "/redirect", Status: "302", NoRedirect: true}); err != nil {
		t.Errorf("checking redirect response: %v", err)
	}
	if err := checkHTTP(context.Background(), healthcheckArgs{URL: server.URL + "/redirect", Status: "204", NoRedirect: true}); err == nil {
		t.Error("expected redirect response to fail when status 204 is required")
	}
}

func TestCheckHTTPDefaultStatus(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		status, err := strconv.Atoi(strings.TrimPrefix(request.URL.Path, "/"))
		if err != nil {
			t.Errorf("invalid test status: %v", err)
			writer.WriteHeader(http.StatusInternalServerError)
			return
		}
		writer.WriteHeader(status)
	}))
	t.Cleanup(server.Close)

	for _, test := range []struct {
		statusCode int
		noRedirect bool
		status     string
		wantOK     bool
	}{
		{200, false, "", true},
		{299, false, "", true},
		{300, false, "", false},
		{399, false, "", false},
		{200, true, "", true},
		{299, true, "", true},
		{300, true, "", true},
		{399, true, "", true},
		{400, true, "", false},
		{300, true, "200-299", false},
		{400, true, "400", true},
	} {
		args := healthcheckArgs{
			URL:        server.URL + "/" + strconv.Itoa(test.statusCode),
			NoRedirect: test.noRedirect,
			Status:     test.status,
		}
		if err := checkHTTP(context.Background(), args); (err == nil) != test.wantOK {
			t.Errorf("status %d, noRedirect=%t, explicit status %q: error = %v, want success %t", test.statusCode, test.noRedirect, test.status, err, test.wantOK)
		}
	}
}

func TestCheckHTTPLiteralBody(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, _ *http.Request) {
		if _, err := writer.Write([]byte("healthy")); err != nil {
			t.Errorf("writer.Write() error = %v", err)
		}
	}))
	t.Cleanup(server.Close)

	body := "healthy"
	if err := checkHTTP(context.Background(), healthcheckArgs{URL: server.URL, Body: &body}); err != nil {
		t.Errorf("checkHTTP() error = %v", err)
	}
}

func TestCheckHTTPOnlyAllowsOneBodyValidation(t *testing.T) {
	body := "healthy"
	err := checkHTTP(context.Background(), healthcheckArgs{URL: "http://localhost", Body: &body, BodyRegex: "healthy"})
	if err == nil || !strings.Contains(err.Error(), "use only one of body, bodyRegex, and bodyJSON") {
		t.Errorf("checkHTTP() error = %v, want mutually-exclusive body-validation error", err)
	}
}

func TestCheckFile(t *testing.T) {
	filePath := filepath.Join(t.TempDir(), "status.txt")
	if err := os.WriteFile(filePath, []byte("ready"), 0o600); err != nil {
		t.Fatalf("os.WriteFile() error = %v", err)
	}

	fileURL := (&url.URL{Scheme: "file", Path: filePath}).String()
	if err := checkFile(healthcheckArgs{URL: fileURL}); err != nil {
		t.Errorf("checkFile() error = %v", err)
	}
}

func TestCheckFileBodyValidation(t *testing.T) {
	filePath := filepath.Join(t.TempDir(), "status.json")
	if err := os.WriteFile(filePath, []byte(`{"healthy":true}`), 0o600); err != nil {
		t.Fatalf("os.WriteFile() error = %v", err)
	}

	fileURL := (&url.URL{Scheme: "file", Path: filePath}).String()
	literalBody := `{"healthy":true}`
	for _, test := range []struct {
		name string
		args healthcheckArgs
	}{
		{
			name: "literal",
			args: healthcheckArgs{URL: fileURL, Body: &literalBody},
		},
		{
			name: "regex",
			args: healthcheckArgs{URL: fileURL, BodyRegex: `"healthy":true`},
		},
		{
			name: "JSON",
			args: healthcheckArgs{URL: fileURL, BodyJSON: ".healthy == true"},
		},
	} {
		t.Run(test.name, func(t *testing.T) {
			if err := checkFile(test.args); err != nil {
				t.Errorf("checkFile() error = %v", err)
			}
		})
	}
}

func TestCheckTCP(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("net.Listen() error = %v", err)
	}
	t.Cleanup(func() { _ = listener.Close() })

	accepted := make(chan struct{})
	go func() {
		connection, acceptErr := listener.Accept()
		if acceptErr == nil {
			_ = connection.Close()
			close(accepted)
		}
	}()

	err = checkTCP(context.Background(), healthcheckArgs{URL: "tcp://" + listener.Addr().String()})
	if err != nil {
		t.Errorf("checkTCP() error = %v", err)
	}

	select {
	case <-accepted:
	case <-time.After(time.Second):
		t.Error("TCP listener did not accept the health check connection")
	}
}

func TestCheckHTTPMutualTLS(t *testing.T) {
	credentials := newMutualTLSCredentials(t)
	server := httptest.NewUnstartedServer(http.HandlerFunc(func(writer http.ResponseWriter, _ *http.Request) {
		writer.WriteHeader(http.StatusNoContent)
	}))
	server.TLS = &tls.Config{
		Certificates: []tls.Certificate{credentials.serverCertificate},
		ClientAuth:   tls.RequireAndVerifyClientCert,
		ClientCAs:    credentials.clientCAs,
	}
	server.StartTLS()
	t.Cleanup(server.Close)

	err := checkHTTP(context.Background(), healthcheckArgs{
		URL:             server.URL,
		TLSServerCACert: credentials.caCertificatePath,
		TLSClientCert:   credentials.clientCertificatePath,
		TLSClientKey:    credentials.clientKeyPath,
		Status:          "204",
	})
	if err != nil {
		t.Errorf("checkHTTP() error = %v", err)
	}
}

func TestCheckTCPMutualTLS(t *testing.T) {
	credentials := newMutualTLSCredentials(t)
	listener, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{
		Certificates: []tls.Certificate{credentials.serverCertificate},
		ClientAuth:   tls.RequireAndVerifyClientCert,
		ClientCAs:    credentials.clientCAs,
	})
	if err != nil {
		t.Fatalf("tls.Listen() error = %v", err)
	}
	t.Cleanup(func() { _ = listener.Close() })

	accepted := make(chan error, 1)
	go func() {
		connection, acceptErr := listener.Accept()
		if acceptErr != nil {
			accepted <- acceptErr
			return
		}
		defer func() { _ = connection.Close() }()

		accepted <- connection.(*tls.Conn).Handshake()
	}()

	err = checkTCP(context.Background(), healthcheckArgs{
		URL:             "tcp://" + strings.Replace(listener.Addr().String(), "127.0.0.1", "localhost", 1),
		TLSServerCACert: credentials.caCertificatePath,
		TLSClientCert:   credentials.clientCertificatePath,
		TLSClientKey:    credentials.clientKeyPath,
	})
	if err != nil {
		t.Errorf("checkTCP() error = %v", err)
	}

	select {
	case acceptErr := <-accepted:
		if acceptErr != nil {
			t.Errorf("mutual TLS handshake error = %v", acceptErr)
		}
	case <-time.After(time.Second):
		t.Error("TCP listener did not accept the mutual TLS health check connection")
	}
}

func TestTLSClientConfigRequiresCertificateAndKey(t *testing.T) {
	for _, args := range []healthcheckArgs{
		{TLSClientCert: "cert.pem"},
		{TLSClientKey: "key.pem"},
	} {
		if _, err := tlsClientConfig(args); err == nil || !strings.Contains(err.Error(), "both tlsClientCert and tlsClientKey") {
			t.Errorf("tlsClientConfig(%+v) error = %v, want incomplete client-certificate error", args, err)
		}
	}
}

type mutualTLSCredentials struct {
	caCertificatePath     string
	clientCertificatePath string
	clientKeyPath         string
	clientCAs             *x509.CertPool
	serverCertificate     tls.Certificate
}

func newMutualTLSCredentials(t *testing.T) mutualTLSCredentials {
	t.Helper()

	certificateAuthorityKey, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("ecdsa.GenerateKey() error = %v", err)
	}
	now := time.Now()
	certificateAuthorityTemplate := &x509.Certificate{
		SerialNumber:          big.NewInt(1),
		Subject:               pkix.Name{CommonName: "healthcheck test CA"},
		NotBefore:             now.Add(-time.Hour),
		NotAfter:              now.Add(time.Hour),
		IsCA:                  true,
		BasicConstraintsValid: true,
		KeyUsage:              x509.KeyUsageCertSign | x509.KeyUsageDigitalSignature,
	}
	certificateAuthorityDER, err := x509.CreateCertificate(rand.Reader, certificateAuthorityTemplate, certificateAuthorityTemplate, &certificateAuthorityKey.PublicKey, certificateAuthorityKey)
	if err != nil {
		t.Fatalf("x509.CreateCertificate() for CA error = %v", err)
	}
	certificateAuthority, err := x509.ParseCertificate(certificateAuthorityDER)
	if err != nil {
		t.Fatalf("x509.ParseCertificate() for CA error = %v", err)
	}
	certificateAuthorityPEM := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: certificateAuthorityDER})

	directory := t.TempDir()
	caCertificatePath := filepath.Join(directory, "ca.pem")
	if writeErr := os.WriteFile(caCertificatePath, certificateAuthorityPEM, 0o600); writeErr != nil {
		t.Fatalf("os.WriteFile() for CA error = %v", writeErr)
	}

	serverCertificatePEM, serverKeyPEM := newSignedCertificate(t, certificateAuthority, certificateAuthorityKey, 2, []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth}, []string{"localhost"}, []net.IP{net.ParseIP("127.0.0.1")})
	serverCertificate, err := tls.X509KeyPair(serverCertificatePEM, serverKeyPEM)
	if err != nil {
		t.Fatalf("tls.X509KeyPair() for server error = %v", err)
	}

	clientCertificatePEM, clientKeyPEM := newSignedCertificate(t, certificateAuthority, certificateAuthorityKey, 3, []x509.ExtKeyUsage{x509.ExtKeyUsageClientAuth}, nil, nil)
	clientCertificatePath := filepath.Join(directory, "cert.pem")
	clientKeyPath := filepath.Join(directory, "key.pem")
	if writeErr := os.WriteFile(clientCertificatePath, clientCertificatePEM, 0o600); writeErr != nil {
		t.Fatalf("os.WriteFile() for client certificate error = %v", writeErr)
	}
	if writeErr := os.WriteFile(clientKeyPath, clientKeyPEM, 0o600); writeErr != nil {
		t.Fatalf("os.WriteFile() for client key error = %v", writeErr)
	}

	clientCAs := x509.NewCertPool()
	if !clientCAs.AppendCertsFromPEM(certificateAuthorityPEM) {
		t.Fatal("client CA pool did not accept the test CA certificate")
	}

	return mutualTLSCredentials{
		caCertificatePath:     caCertificatePath,
		clientCertificatePath: clientCertificatePath,
		clientKeyPath:         clientKeyPath,
		clientCAs:             clientCAs,
		serverCertificate:     serverCertificate,
	}
}

func newSignedCertificate(t *testing.T, certificateAuthority *x509.Certificate, certificateAuthorityKey *ecdsa.PrivateKey, serialNumber int64, usages []x509.ExtKeyUsage, dnsNames []string, ipAddresses []net.IP) ([]byte, []byte) {
	t.Helper()

	privateKey, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("ecdsa.GenerateKey() error = %v", err)
	}
	certificateTemplate := &x509.Certificate{
		SerialNumber: big.NewInt(serialNumber),
		Subject:      pkix.Name{CommonName: "healthcheck test certificate"},
		NotBefore:    time.Now().Add(-time.Hour),
		NotAfter:     time.Now().Add(time.Hour),
		KeyUsage:     x509.KeyUsageDigitalSignature | x509.KeyUsageKeyEncipherment,
		ExtKeyUsage:  usages,
		DNSNames:     dnsNames,
		IPAddresses:  ipAddresses,
	}
	certificateDER, err := x509.CreateCertificate(rand.Reader, certificateTemplate, certificateAuthority, &privateKey.PublicKey, certificateAuthorityKey)
	if err != nil {
		t.Fatalf("x509.CreateCertificate() error = %v", err)
	}
	privateKeyDER, err := x509.MarshalPKCS8PrivateKey(privateKey)
	if err != nil {
		t.Fatalf("x509.MarshalPKCS8PrivateKey() error = %v", err)
	}

	return pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: certificateDER}), pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: privateKeyDER})
}

func TestTCPAddress(t *testing.T) {
	tests := []struct {
		name     string
		endpoint string
		want     string
		wantErr  string
	}{
		{
			name:     "hostname",
			endpoint: "tcp://localhost:139",
			want:     "localhost:139",
		},
		{
			name:     "IPv6",
			endpoint: "tcp://[::1]:2375",
			want:     "[::1]:2375",
		},
		{
			name:     "missing port",
			endpoint: "tcp://localhost",
			wantErr:  "host and port",
		},
		{
			name:     "path is not supported",
			endpoint: "tcp://localhost:139/health",
			wantErr:  "only a host and port",
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			endpoint, err := url.Parse(test.endpoint)
			if err != nil {
				t.Fatalf("url.Parse() error = %v", err)
			}

			address, err := tcpAddress(endpoint)
			if test.wantErr == "" {
				if err != nil {
					t.Fatalf("tcpAddress() error = %v", err)
				}
				if address != test.want {
					t.Errorf("tcpAddress() = %q, want %q", address, test.want)
				}
				return
			}

			if err == nil || !strings.Contains(err.Error(), test.wantErr) {
				t.Errorf("tcpAddress() error = %v, want error containing %q", err, test.wantErr)
			}
		})
	}
}

func TestFormatLogMessage(t *testing.T) {
	message := formatLogMessage("ERROR", "first %s\nsecond line %d\n", "line", 2)

	const prefixPattern = `\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z \[healthcheck\]: `
	expectedPattern := "^" + prefixPattern + "\\[ERROR\\] first line\\n" + prefixPattern + "\\[ERROR\\] second line 2\\n$"
	if matched, err := regexp.MatchString(expectedPattern, message); err != nil || !matched {
		t.Errorf("formatLogMessage() = %q, want ISO 8601 timestamps and healthcheck prefixes", message)
	}
}

func TestPrintLogFormatsMessage(t *testing.T) {
	var output bytes.Buffer
	if err := printLog(&output, "WARNING", "healthcheck failed with status %d", 503); err != nil {
		t.Fatalf("printLog() error = %v", err)
	}

	const expectedPattern = `^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z \[healthcheck\]: \[WARNING\] healthcheck failed with status 503\n$`
	if matched, err := regexp.MatchString(expectedPattern, output.String()); err != nil || !matched {
		t.Errorf("printLog() = %q, want a formatted healthcheck log entry", output.String())
	}
}

func TestLogWritesToStderrAndLogFile(t *testing.T) {
	logFilePath := filepath.Join(t.TempDir(), "healthcheck.log")
	stderrFile, err := os.CreateTemp(t.TempDir(), "stderr")
	if err != nil {
		t.Fatalf("os.CreateTemp() error = %v", err)
	}

	originalLogFile := healthcheckLogFile
	originalStderr := os.Stderr
	healthcheckLogFile = logFilePath
	os.Stderr = stderrFile
	t.Cleanup(func() {
		healthcheckLogFile = originalLogFile
		os.Stderr = originalStderr
		_ = stderrFile.Close()
	})

	log("INFO", "Success")
	if closeErr := stderrFile.Close(); closeErr != nil {
		t.Fatalf("stderrFile.Close() error = %v", closeErr)
	}
	os.Stderr = originalStderr

	stderrOutput, err := os.ReadFile(stderrFile.Name())
	if err != nil {
		t.Fatalf("os.ReadFile(stderr) error = %v", err)
	}
	logOutput, err := os.ReadFile(logFilePath)
	if err != nil {
		t.Fatalf("os.ReadFile(log) error = %v", err)
	}

	for destination, output := range map[string]string{"stderr": string(stderrOutput), "log file": string(logOutput)} {
		if !strings.Contains(output, "[INFO] Success\n") {
			t.Errorf("%s = %q, want an INFO log entry", destination, output)
		}
	}
}

func TestValidateJSONBody(t *testing.T) {
	tests := []struct {
		name    string
		query   string
		body    string
		wantErr string
	}{
		{
			name:  "truthy result",
			query: ".status == \"ok\"",
			body:  `{"status":"ok"}`,
		},
		{
			name:    "false result",
			query:   ".status == \"ok\"",
			body:    `{"status":"unhealthy"}`,
			wantErr: "jq query result is false",
		},
		{
			name:    "null result",
			query:   ".missing",
			body:    `{"status":"ok"}`,
			wantErr: "jq query result is null",
		},
		{
			name:    "no result",
			query:   "empty",
			body:    `{"status":"ok"}`,
			wantErr: "jq query produced no results",
		},
		{
			name:    "invalid JSON",
			query:   ".status == \"ok\"",
			body:    `{"status":}`,
			wantErr: "invalid JSON",
		},
		{
			name:    "multiple JSON values",
			query:   ".status == \"ok\"",
			body:    `{"status":"ok"} {"status":"ok"}`,
			wantErr: "multiple JSON values",
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			query, err := gojq.Parse(test.query)
			if err != nil {
				t.Fatalf("gojq.Parse() error = %v", err)
			}

			err = validateJSONBody(query, []byte(test.body))
			if test.wantErr == "" {
				if err != nil {
					t.Fatalf("validateJSONBody() error = %v", err)
				}
				return
			}
			if err == nil || !strings.Contains(err.Error(), test.wantErr) {
				t.Errorf("validateJSONBody() error = %v, want error containing %q", err, test.wantErr)
			}
		})
	}
}

func TestHTTPBasicAuthEnvironmentExpansion(t *testing.T) {
	t.Setenv("HEALTHCHECK_MISSING_742381", "")
	if err := os.Unsetenv("HEALTHCHECK_MISSING_742381"); err != nil {
		t.Fatal(err)
	}
	username := "test-user"
	password := "p@ss:'\"#${LITERAL}\\value"
	t.Setenv("HEALTHCHECK_HTTP_USER", username)
	t.Setenv("HEALTHCHECK_HTTP_PASSWORD", password)
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		gotUser, gotPassword, ok := request.BasicAuth()
		if !ok || gotUser != username || gotPassword != password {
			writer.WriteHeader(http.StatusUnauthorized)
			return
		}
		writer.WriteHeader(http.StatusOK)
	}))
	defer server.Close()
	input := fmt.Sprintf(`{"url":%q,"basicAuthUsername":"${HEALTHCHECK_HTTP_USER}","basicAuthPassword":"${HEALTHCHECK_HTTP_PASSWORD}"}`, server.URL)
	var endpoint healthcheckArgs
	if err := endpoint.UnmarshalText([]byte(input)); err != nil {
		t.Fatal(err)
	}
	if err := checkEndpoint(endpoint); err != nil {
		t.Fatalf("HTTP Basic Auth with expanded credentials: %v", err)
	}
	for _, field := range []string{"basicAuthUsername", "basicAuthPassword"} {
		input := fmt.Sprintf(`{"url":"https://localhost","%s":"${HEALTHCHECK_MISSING_742381}"}`, field)
		if err := endpoint.UnmarshalText([]byte(input)); err == nil || !strings.Contains(err.Error(), field) {
			t.Errorf("missing environment variable for %s: %v", field, err)
		}
	}
}
