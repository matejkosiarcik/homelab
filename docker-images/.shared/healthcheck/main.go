package main

import (
	"bytes"
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/alexflint/go-arg"
	"github.com/itchyny/gojq"
	"gopkg.in/yaml.v3"
)

var healthcheckLogFile = "/homelab/logs/healthcheck/healthcheck.log"

const checkTimeout = 5 * time.Second

var urlEnvironmentVariable = regexp.MustCompile(`\$\{([A-Za-z_][A-Za-z0-9_]*)(?::-([^}]*))?\}`)

type healthcheckArgs struct {
	URL                  string  `json:"url" yaml:"url"`
	Method               string  `json:"method" yaml:"method"`
	Body                 *string `json:"body" yaml:"body"`
	BodyRegex            string  `json:"bodyRegex" yaml:"bodyRegex"`
	BodyJSON             string  `json:"bodyJSON" yaml:"bodyJSON"`
	Status               string  `json:"status" yaml:"status"`
	Insecure             bool    `json:"insecure" yaml:"insecure"`
	NoRedirect           bool    `json:"noRedirect" yaml:"noRedirect"`
	MaxRedirects         *int    `json:"maxRedirects" yaml:"maxRedirects"`
	Timeout              string  `json:"timeout" yaml:"timeout"`
	ProcessArgument      string  `json:"processArgument" yaml:"processArgument"`
	TLSServerCACert      string  `json:"tlsServerCACert" yaml:"tlsServerCACert"`
	TLSClientCert        string  `json:"tlsClientCert" yaml:"tlsClientCert"`
	TLSClientKey         string  `json:"tlsClientKey" yaml:"tlsClientKey"`
	BasicAuthUsername    string  `json:"basicAuthUsername" yaml:"basicAuthUsername"`
	BasicAuthPassword    string  `json:"basicAuthPassword" yaml:"basicAuthPassword"`
	BasicAuthUsernameEnv string  `json:"basicAuthUsernameEnv" yaml:"basicAuthUsernameEnv"`
	BasicAuthPasswordEnv string  `json:"basicAuthPasswordEnv" yaml:"basicAuthPasswordEnv"`
}

type commandArgs struct {
	Endpoints []healthcheckArgs `arg:"--endpoint,separate,required" help:"Endpoint as a JSON or YAML object; repeat for multiple checks"`
}

func (commandArgs) Epilogue() string {
	return `Endpoint JSON or YAML fields:
		url                    Required cmd, file, http, https, tcp, tcpl, udpl, or process URL; expands ${NAME} and ${NAME:-default}
		method                 HTTP method (default: GET)
		body                   Exact response or file body
		bodyRegex              Regular expression for the response or file body
		bodyJSON               jq query that must return a truthy result
		status                 HTTP status codes and ranges, e.g. "200,400-404" (default: "200-299", or "200-399" with noRedirect)
		insecure               Skip TLS certificate verification (default: false)
		noRedirect             Check the response without following redirects (default: false; redirect targets are still validated)
		maxRedirects           Maximum redirects to follow (default: 10; 0 rejects redirects unless noRedirect is true)
		timeout                Endpoint timeout as a duration, e.g. "10s" (default: 5s)
		processArgument        Require an exact argument in a process URL check
		tlsServerCACert        PEM server CA certificate path
		tlsClientCert          PEM client certificate path
		tlsClientKey           PEM client private key path
		basicAuthUsername      HTTP Basic Auth username
		basicAuthPassword      HTTP Basic Auth password
		basicAuthUsernameEnv   Environment variable containing the username
		basicAuthPasswordEnv   Environment variable containing the password
	Remote hosts must be localhost, 127.0.0.1, ::1, an RFC 1918 IPv4 address, a single-label name resolving to one of those addresses, or a subdomain of matejhome.com.
	A cmd:// URL runs the command directly, with whitespace-separated arguments and shell-style quotes and escapes; shell operators are not interpreted.
	Command URL environment variables are expanded within each argument after splitting.
	Use at most one of body, bodyRegex, and bodyJSON per endpoint.`
}

func (args *healthcheckArgs) UnmarshalText(data []byte) error {
	// Decode into a separate value so that invalid input cannot leave partial settings.
	type endpointConfig healthcheckArgs
	var endpoint endpointConfig
	if json.Valid(data) {
		if !bytes.HasPrefix(bytes.TrimSpace(data), []byte("{")) {
			return errors.New("endpoint must be a JSON or YAML object")
		}
		decoder := json.NewDecoder(bytes.NewReader(data))
		decoder.DisallowUnknownFields()
		if err := decoder.Decode(&endpoint); err != nil {
			return fmt.Errorf("invalid endpoint JSON: %w", err)
		}
	} else {
		decoder := yaml.NewDecoder(bytes.NewReader(data))
		decoder.KnownFields(true)
		if err := decoder.Decode(&endpoint); err != nil {
			return fmt.Errorf("invalid endpoint YAML: %w", err)
		}
		var extra any
		if err := decoder.Decode(&extra); err != io.EOF {
			return errors.New("endpoint must contain exactly one YAML document")
		}
	}
	if endpoint.URL == "" {
		return errors.New("endpoint url is required")
	}
	if !strings.HasPrefix(strings.ToLower(endpoint.URL), "cmd://") {
		expanded, err := expandURLVariables(endpoint.URL)
		if err != nil {
			return err
		}
		endpoint.URL = expanded
	}
	if endpoint.URL == "" {
		return errors.New("endpoint url is empty after environment expansion")
	}
	if endpoint.Method == "" {
		endpoint.Method = http.MethodGet
	}
	*args = healthcheckArgs(endpoint)
	return nil
}

func expandURLVariables(value string) (string, error) {
	var missingVariable string
	expanded := urlEnvironmentVariable.ReplaceAllStringFunc(value, func(placeholder string) string {
		parts := urlEnvironmentVariable.FindStringSubmatch(placeholder)
		value, exists := os.LookupEnv(parts[1])
		if (!exists || value == "") && strings.Contains(placeholder, ":-") {
			return parts[2]
		}
		if !exists && missingVariable == "" {
			missingVariable = parts[1]
		}
		return value
	})
	if missingVariable != "" {
		return "", fmt.Errorf("endpoint URL environment variable is unset: %s", missingVariable)
	}
	return expanded, nil
}

func isAllowedLocalAddress(address netip.Addr) bool {
	return address == netip.AddrFrom4([4]byte{127, 0, 0, 1}) || address == netip.IPv6Loopback() || (address.Is4() && address.IsPrivate())
}

func isSingleLabel(host string) bool {
	if len(host) == 0 || len(host) > 63 || host[0] == '-' || host[len(host)-1] == '-' {
		return false
	}
	for _, char := range strings.ToLower(host) {
		if (char < 'a' || char > 'z') && (char < '0' || char > '9') && char != '-' {
			return false
		}
	}
	return true
}

func validateNetworkHost(host string) error {
	if strings.EqualFold(host, "localhost") {
		return nil
	}
	if address, err := netip.ParseAddr(host); err == nil {
		if isAllowedLocalAddress(address) {
			return nil
		}
		return fmt.Errorf("network host %q is not allowed", host)
	}
	if isSingleLabel(host) {
		return nil
	}

	name := strings.ToLower(strings.TrimSuffix(host, "."))
	if len(name) <= 253 && strings.HasSuffix(name, ".matejhome.com") {
		valid := true
		for _, label := range strings.Split(name, ".") {
			if len(label) == 0 || len(label) > 63 || label[0] == '-' || label[len(label)-1] == '-' {
				valid = false
				break
			}
			for _, char := range label {
				if (char < 'a' || char > 'z') && (char < '0' || char > '9') && char != '-' {
					valid = false
					break
				}
			}
		}
		if valid {
			return nil
		}
	}
	return fmt.Errorf("network host %q is not allowed", host)
}

func resolveLocalHost(ctx context.Context, host string, lookup func(context.Context, string, string) ([]netip.Addr, error)) ([]netip.Addr, error) {
	addresses, err := lookup(ctx, "ip", host)
	if err != nil {
		return nil, fmt.Errorf("resolving network host %q: %w", host, err)
	}
	var allowed []netip.Addr
	for _, address := range addresses {
		if isAllowedLocalAddress(address) {
			allowed = append(allowed, address)
		}
	}
	if len(allowed) == 0 {
		return nil, fmt.Errorf("network host %q has no allowed local addresses", host)
	}
	return allowed, nil
}

func dialAllowedContext(ctx context.Context, network, address string) (net.Conn, error) {
	return dialAllowedContextWithResolver(ctx, network, address, net.DefaultResolver.LookupNetIP)
}

func dialAllowedContextWithResolver(ctx context.Context, network, address string, lookup func(context.Context, string, string) ([]netip.Addr, error)) (net.Conn, error) {
	host, port, err := net.SplitHostPort(address)
	if err != nil {
		return nil, fmt.Errorf("invalid network address %q: %w", address, err)
	}
	if err := validateNetworkHost(host); err != nil {
		return nil, err
	}
	dialer := &net.Dialer{}
	if !isSingleLabel(host) || isIPLiteral(host) {
		return dialer.DialContext(ctx, network, address)
	}
	var addresses []netip.Addr
	if strings.EqualFold(host, "localhost") {
		addresses = []netip.Addr{netip.MustParseAddr("127.0.0.1"), netip.IPv6Loopback()}
	} else {
		addresses, err = resolveLocalHost(ctx, host, lookup)
		if err != nil {
			return nil, err
		}
	}
	var lastErr error
	for _, localAddress := range addresses {
		connection, err := dialer.DialContext(ctx, network, net.JoinHostPort(localAddress.String(), port))
		if err == nil {
			return connection, nil
		}
		lastErr = err
	}
	return nil, lastErr
}

func isIPLiteral(host string) bool {
	_, err := netip.ParseAddr(host)
	return err == nil
}

func checkTCP(ctx context.Context, args healthcheckArgs) error {
	endpoint, err := url.Parse(args.URL)
	if err != nil {
		return fmt.Errorf("parsing TCP URL: %w", err)
	}

	address, err := tcpAddress(endpoint)
	if err != nil {
		return err
	}
	if err := validateNetworkHost(endpoint.Hostname()); err != nil {
		return err
	}

	tlsConfig, err := tlsClientConfig(args)
	if err != nil {
		return fmt.Errorf("configuring TLS: %w", err)
	}

	connection, err := dialAllowedContext(ctx, "tcp", address)
	if err != nil {
		return fmt.Errorf("connecting to TCP address %q: %w", address, err)
	}
	if tlsConfig != nil {
		if tlsConfig.ServerName == "" {
			tlsConfig.ServerName = endpoint.Hostname()
		}
		tlsConnection := tls.Client(connection, tlsConfig)
		if err := tlsConnection.HandshakeContext(ctx); err != nil {
			_ = connection.Close()
			return fmt.Errorf("connecting to TCP address %q: %w", address, err)
		}
		connection = tlsConnection
	}

	return connection.Close()
}

func tlsClientConfig(args healthcheckArgs) (*tls.Config, error) {
	if (args.TLSClientCert == "") != (args.TLSClientKey == "") {
		return nil, errors.New("mutual TLS requires both tlsClientCert and tlsClientKey")
	}

	if args.TLSServerCACert == "" && args.TLSClientCert == "" && !args.Insecure {
		return nil, nil
	}

	config := &tls.Config{}
	if args.Insecure {
		config.InsecureSkipVerify = true // #nosec G402 -- explicit health-check opt-in for an internal endpoint
	}

	if args.TLSServerCACert != "" {
		certificateAuthorityPEM, err := os.ReadFile(args.TLSServerCACert)
		if err != nil {
			return nil, fmt.Errorf("reading TLS server CA certificate %q: %w", args.TLSServerCACert, err)
		}

		certificateAuthorities, err := x509.SystemCertPool()
		if err != nil || certificateAuthorities == nil {
			certificateAuthorities = x509.NewCertPool()
		}
		if !certificateAuthorities.AppendCertsFromPEM(certificateAuthorityPEM) {
			return nil, fmt.Errorf("parsing TLS server CA certificate %q: no PEM certificates found", args.TLSServerCACert)
		}
		config.RootCAs = certificateAuthorities
	}

	if args.TLSClientCert != "" {
		certificate, err := tls.LoadX509KeyPair(args.TLSClientCert, args.TLSClientKey)
		if err != nil {
			return nil, fmt.Errorf("loading TLS client certificate and key: %w", err)
		}
		config.Certificates = []tls.Certificate{certificate}
	}

	return config, nil
}

func tcpAddress(endpoint *url.URL) (string, error) {
	if endpoint.Host == "" {
		return "", errors.New("TCP URL must include a host and port")
	}
	if endpoint.User != nil || endpoint.Path != "" || endpoint.RawQuery != "" || endpoint.Fragment != "" {
		return "", errors.New("TCP URL must contain only a host and port")
	}

	host, port, err := net.SplitHostPort(endpoint.Host)
	if err != nil || host == "" || port == "" {
		return "", errors.New("TCP URL must include a host and port")
	}

	return endpoint.Host, nil
}

// Inspect sockets without connecting to them on every healthcheck
func checkListener(args healthcheckArgs, protocol string) error {
	endpoint, err := url.Parse(args.URL)
	if err != nil {
		return fmt.Errorf("parsing %s listener URL: %w", strings.ToUpper(protocol), err)
	}
	host, portText, err := net.SplitHostPort(endpoint.Host)
	if err != nil || host != "" || endpoint.User != nil || endpoint.Path != "" || endpoint.RawQuery != "" || endpoint.Fragment != "" {
		return fmt.Errorf("%s listener URL must contain only a port, for example %sl://:6789", strings.ToUpper(protocol), protocol)
	}
	port, err := strconv.Atoi(portText)
	if err != nil || port < 1 || port > 65535 {
		return fmt.Errorf("%s listener URL must contain a valid port", strings.ToUpper(protocol))
	}
	return findListener("/proc/net", protocol, port)
}

func findListener(procNetDir, protocol string, port int) error {
	state := "0A"
	if protocol == "udp" {
		state = "07"
	}
	readTable := false
	for _, table := range []string{protocol, protocol + "6"} {
		data, err := os.ReadFile(filepath.Join(procNetDir, table))
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			return fmt.Errorf("reading %s socket table: %w", strings.ToUpper(protocol), err)
		}
		readTable = true
		for _, line := range strings.Split(string(data), "\n") {
			fields := strings.Fields(line)
			if len(fields) < 4 || fields[3] != state {
				continue
			}
			_, portHex, found := strings.Cut(fields[1], ":")
			parsedPort, err := strconv.ParseUint(portHex, 16, 16)
			if found && err == nil && int(parsedPort) == port {
				return nil
			}
		}
	}
	if !readTable {
		return fmt.Errorf("%s socket tables are unavailable", strings.ToUpper(protocol))
	}
	return fmt.Errorf("no %s listener on port %d", strings.ToUpper(protocol), port)
}

func checkProcess(args healthcheckArgs) error {
	endpoint, err := url.Parse(args.URL)
	if err != nil {
		return fmt.Errorf("parsing process URL: %w", err)
	}
	name := strings.TrimPrefix(endpoint.Path, "/")
	if endpoint.Host != "" || endpoint.User != nil || endpoint.RawQuery != "" || endpoint.Fragment != "" || name == "" || strings.Contains(name, "/") || name == "." || name == ".." {
		return errors.New("process URL must contain one executable name, for example process:///supercronic")
	}
	return findProcess("/proc", name, args.ProcessArgument)
}

func findProcess(procDir, name, argument string) error {
	entries, err := os.ReadDir(procDir)
	if err != nil {
		return fmt.Errorf("reading process directory: %w", err)
	}
	selfPID := os.Getpid()
	for _, entry := range entries {
		pid, err := strconv.Atoi(entry.Name())
		if err != nil || !entry.IsDir() || pid == selfPID {
			continue
		}
		cmdline, err := os.ReadFile(filepath.Join(procDir, entry.Name(), "cmdline"))
		if err != nil || len(cmdline) == 0 {
			continue
		}
		arguments := bytes.Split(cmdline, []byte{0})
		if filepath.Base(string(arguments[0])) != name {
			continue
		}
		if argument == "" {
			return nil
		}
		for _, value := range arguments[1:] {
			if string(value) == argument {
				return nil
			}
		}
	}
	if argument != "" {
		return fmt.Errorf("process %q with argument %q is not running", name, argument)
	}
	return fmt.Errorf("process %q is not running", name)
}

func checkFile(args healthcheckArgs) error {
	endpoint, err := url.Parse(args.URL)
	if err != nil {
		return fmt.Errorf("parsing file URL: %w", err)
	}
	if endpoint.Host != "" && endpoint.Host != "localhost" {
		return fmt.Errorf("file URL host must be empty or localhost: %q", endpoint.Host)
	}
	if endpoint.User != nil || endpoint.RawQuery != "" || endpoint.Fragment != "" {
		return errors.New("file URL must not contain user info, a query, or a fragment")
	}
	if endpoint.Path == "" || !filepath.IsAbs(endpoint.Path) {
		return errors.New("file URL must include an absolute path")
	}

	fileInfo, err := os.Stat(endpoint.Path)
	if err != nil {
		return fmt.Errorf("stating file %q: %w", endpoint.Path, err)
	}
	if fileInfo.IsDir() {
		return fmt.Errorf("file path is a directory: %q", endpoint.Path)
	}

	bodyValidator, err := newBodyValidator(args)
	if err != nil {
		return err
	}
	if !bodyValidator.enabled() {
		return nil
	}

	body, err := os.ReadFile(endpoint.Path)
	if err != nil {
		return fmt.Errorf("reading file %q: %w", endpoint.Path, err)
	}
	if err := bodyValidator.validate(body); err != nil {
		return fmt.Errorf("file body validation failed: %w", err)
	}

	return nil
}

func touchLogFile() error {
	logFile, err := os.OpenFile(healthcheckLogFile, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
	if err != nil {
		return fmt.Errorf("could not touch logfile %s: %w", healthcheckLogFile, err)
	}
	defer func() { _ = logFile.Close() }()

	return nil
}

// nolint:errcheck
func log(level string, format string, args ...any) {
	_ = printLog(os.Stderr, level, format, args...)

	logFile, err := os.OpenFile(healthcheckLogFile, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
	if err != nil {
		_ = printLog(os.Stderr, "ERROR", "Could not open logfile %s: %v", healthcheckLogFile, err)
		return
	}
	defer func() { _ = logFile.Close() }()

	if err := printLog(logFile, level, format, args...); err != nil {
		_ = printLog(os.Stderr, "ERROR", "Could not write to logfile %s: %v", healthcheckLogFile, err)
	}
}

func printLog(writer io.Writer, level string, format string, args ...any) error {
	_, err := fmt.Fprint(writer, formatLogMessage(level, format, args...))

	return err
}

func formatLogMessage(level string, format string, args ...any) string {
	message := fmt.Sprintf(format, args...)
	prefix := time.Now().UTC().Format("2006-01-02T15:04:05.000Z07:00") + " [healthcheck]: [" + level + "] "
	lines := strings.Split(strings.TrimSuffix(message, "\n"), "\n")

	return prefix + strings.Join(lines, "\n"+prefix) + "\n"
}

func validateJSONBody(query *gojq.Query, bodyBytes []byte) error {
	decoder := json.NewDecoder(bytes.NewReader(bodyBytes))
	decoder.UseNumber()

	var body any
	if err := decoder.Decode(&body); err != nil {
		return fmt.Errorf("invalid JSON: %w", err)
	}

	var extraValue any
	if err := decoder.Decode(&extraValue); err != io.EOF {
		if err == nil {
			return fmt.Errorf("multiple JSON values")
		}
		return fmt.Errorf("invalid JSON: %w", err)
	}

	iterator := query.Run(body)
	var result any
	var hasResult bool
	for {
		value, ok := iterator.Next()
		if !ok {
			break
		}
		if err, ok := value.(error); ok {
			return fmt.Errorf("evaluating jq query: %w", err)
		}

		result = value
		hasResult = true
	}

	if !hasResult {
		return fmt.Errorf("jq query produced no results")
	}
	if result == nil {
		return fmt.Errorf("jq query result is null")
	}
	if resultBoolean, ok := result.(bool); ok && !resultBoolean {
		return fmt.Errorf("jq query result is false")
	}

	return nil
}

type bodyValidator struct {
	literal *string
	regex   *regexp.Regexp
	json    *gojq.Query
}

func newBodyValidator(args healthcheckArgs) (bodyValidator, error) {
	validator := bodyValidator{literal: args.Body}
	bodyValidationCount := 0
	if validator.literal != nil {
		bodyValidationCount++
	}
	if args.BodyRegex != "" {
		bodyValidationCount++
	}
	if args.BodyJSON != "" {
		bodyValidationCount++
	}
	if bodyValidationCount > 1 {
		return bodyValidator{}, errors.New("use only one of body, bodyRegex, and bodyJSON")
	}

	if args.BodyRegex != "" {
		regex, err := regexp.Compile(args.BodyRegex)
		if err != nil {
			return bodyValidator{}, fmt.Errorf("invalid regex for bodyRegex: %w", err)
		}
		validator.regex = regex
	}
	if args.BodyJSON != "" {
		query, err := gojq.Parse(args.BodyJSON)
		if err != nil {
			return bodyValidator{}, fmt.Errorf("invalid jq query for bodyJSON: %w", err)
		}
		validator.json = query
	}

	return validator, nil
}

func (validator bodyValidator) enabled() bool {
	return validator.literal != nil || validator.regex != nil || validator.json != nil
}

func (validator bodyValidator) validate(body []byte) error {
	if validator.literal != nil && !bytes.Equal(body, []byte(*validator.literal)) {
		return fmt.Errorf("does not match literal: %s", body)
	}
	if validator.regex != nil && !validator.regex.Match(body) {
		return fmt.Errorf("does not match regex: %s", body)
	}
	if validator.json != nil {
		if err := validateJSONBody(validator.json, body); err != nil {
			return fmt.Errorf("does not match JSON query: %w", err)
		}
	}

	return nil
}

// nolint:gocyclo
func checkHTTP(ctx context.Context, args healthcheckArgs) error {
	maxRedirects := 10
	if args.MaxRedirects != nil {
		if *args.MaxRedirects < 0 {
			return errors.New("maxRedirects must not be negative")
		}
		maxRedirects = *args.MaxRedirects
	}
	if args.BasicAuthUsername != "" && args.BasicAuthUsernameEnv != "" {
		return errors.New("use only one of basicAuthUsername and basicAuthUsernameEnv")
	}
	if args.BasicAuthPassword != "" && args.BasicAuthPasswordEnv != "" {
		return errors.New("use only one of basicAuthPassword and basicAuthPasswordEnv")
	}
	bodyValidator, err := newBodyValidator(args)
	if err != nil {
		return err
	}

	basicAuthUsername := args.BasicAuthUsername
	if args.BasicAuthUsernameEnv != "" {
		var exists bool
		basicAuthUsername, exists = os.LookupEnv(args.BasicAuthUsernameEnv)
		if !exists {
			return fmt.Errorf("HTTP Basic Auth username environment variable is unset: %s", args.BasicAuthUsernameEnv)
		}
	}

	basicAuthPassword := args.BasicAuthPassword
	if args.BasicAuthPasswordEnv != "" {
		var exists bool
		basicAuthPassword, exists = os.LookupEnv(args.BasicAuthPasswordEnv)
		if !exists {
			return fmt.Errorf("HTTP Basic Auth password environment variable is unset: %s", args.BasicAuthPasswordEnv)
		}
	}

	if (basicAuthUsername == "") != (basicAuthPassword == "") {
		return errors.New("HTTP Basic Auth requires both a username and password")
	}

	var argsStatus = args.Status
	if argsStatus == "" {
		argsStatus = "200-299"
		if args.NoRedirect {
			argsStatus = "200-399"
		}
	}

	// Parse expected status codes
	var expectedStatuses []int
	for status := range strings.SplitSeq(argsStatus, ",") {
		status = strings.TrimSpace(status)

		if strings.Contains(status, "-") {
			parts := strings.Split(status, "-")
			if len(parts) != 2 {
				return fmt.Errorf("invalid HTTP status range for status: %q", status)
			}

			start, err1 := strconv.Atoi(strings.TrimSpace(parts[0]))
			end, err2 := strconv.Atoi(strings.TrimSpace(parts[1]))

			if err1 != nil || err2 != nil || start < 100 || end > 599 || start > end {
				return fmt.Errorf("invalid HTTP status range for status: %q", status)
			}

			for code := start; code <= end; code++ {
				expectedStatuses = append(expectedStatuses, code)
			}
		} else {
			code, parseErr := strconv.Atoi(status)
			if parseErr != nil || code < 100 || code > 599 {
				return fmt.Errorf("invalid HTTP status code for status: %q", status)
			}

			expectedStatuses = append(expectedStatuses, code)
		}
	}

	tlsConfig, err := tlsClientConfig(args)
	if err != nil {
		return fmt.Errorf("configuring TLS: %w", err)
	}

	// Perform HTTP request
	transport := &http.Transport{TLSClientConfig: tlsConfig, DialContext: dialAllowedContext}
	defer transport.CloseIdleConnections()
	client := &http.Client{Transport: transport}
	client.CheckRedirect = func(request *http.Request, via []*http.Request) error {
		if request.URL.Scheme != "http" && request.URL.Scheme != "https" {
			return fmt.Errorf("redirect scheme %q is not allowed", request.URL.Scheme)
		}
		if err := validateNetworkHost(request.URL.Hostname()); err != nil {
			return err
		}
		if args.NoRedirect {
			host := request.URL.Hostname()
			if isSingleLabel(host) && !isIPLiteral(host) && !strings.EqualFold(host, "localhost") {
				if _, err := resolveLocalHost(request.Context(), host, net.DefaultResolver.LookupNetIP); err != nil {
					return err
				}
			}
			return http.ErrUseLastResponse
		}
		if len(via) > maxRedirects {
			return fmt.Errorf("exceeded maximum of %d redirects", maxRedirects)
		}
		return nil
	}
	request, err := http.NewRequestWithContext(ctx, args.Method, args.URL, nil)
	if err != nil {
		return fmt.Errorf("creating request: %w", err)
	}
	if err := validateNetworkHost(request.URL.Hostname()); err != nil {
		return err
	}
	if basicAuthUsername != "" {
		request.SetBasicAuth(basicAuthUsername, basicAuthPassword)
	}
	response, err := client.Do(request)
	if err != nil {
		return fmt.Errorf("performing request: %w", err)
	}
	defer func() { _ = response.Body.Close() }()

	// Validate response status
	if !slices.Contains(expectedStatuses, response.StatusCode) {
		return fmt.Errorf("unexpected response status: %s", response.Status)
	}

	// Validate response body
	if bodyValidator.enabled() {
		// Read response body for validation.
		bodyBytes, err := io.ReadAll(response.Body)
		if err != nil {
			return fmt.Errorf("reading response body: %w", err)
		}

		if err := bodyValidator.validate(bodyBytes); err != nil {
			return fmt.Errorf("response body validation failed: %w", err)
		}
	}

	return nil
}

func splitCommand(command string) ([]string, error) {
	var arguments []string
	var argument strings.Builder
	var quote rune
	escaped, started := false, false
	for _, char := range command {
		switch {
		case escaped:
			argument.WriteRune(char)
			escaped = false
		case char == '\\' && quote != '\'':
			escaped, started = true, true
		case quote != 0 && char == quote:
			quote = 0
		case quote != 0:
			argument.WriteRune(char)
		case char == '\'' || char == '"':
			quote, started = char, true
		case char == ' ' || char == '\t' || char == '\n' || char == '\r':
			if started {
				arguments = append(arguments, argument.String())
				argument.Reset()
				started = false
			}
		default:
			argument.WriteRune(char)
			started = true
		}
	}
	if escaped || quote != 0 {
		return nil, errors.New("command has an unfinished escape or quote")
	}
	if started {
		arguments = append(arguments, argument.String())
	}
	if len(arguments) == 0 || arguments[0] == "" {
		return nil, errors.New("command must include an executable")
	}
	return arguments, nil
}

func checkCommand(ctx context.Context, command string) error {
	arguments, err := splitCommand(command)
	if err != nil {
		return err
	}
	for i, argument := range arguments {
		arguments[i], err = expandURLVariables(argument)
		if err != nil {
			return err
		}
	}
	if arguments[0] == "" {
		return errors.New("command must include an executable")
	}
	if err := exec.CommandContext(ctx, arguments[0], arguments[1:]...).Run(); err != nil {
		if ctx.Err() != nil {
			return fmt.Errorf("command timed out: %w", ctx.Err())
		}
		return fmt.Errorf("command failed: %w", err)
	}
	return nil
}

func checkEndpoint(args healthcheckArgs) error {
	duration := checkTimeout
	if args.Timeout != "" {
		var err error
		duration, err = time.ParseDuration(args.Timeout)
		if err != nil || duration <= 0 {
			return fmt.Errorf("invalid timeout %q: must be a positive duration", args.Timeout)
		}
	}
	ctx, cancel := context.WithTimeout(context.Background(), duration)
	defer cancel()
	result := make(chan error, 1)
	go func() { result <- checkEndpointWithContext(ctx, args) }()
	select {
	case <-ctx.Done():
		return fmt.Errorf("health check timed out: %w", ctx.Err())
	case err := <-result:
		if ctx.Err() != nil {
			return fmt.Errorf("health check timed out: %w", ctx.Err())
		}
		return err
	}
}

func checkEndpointWithContext(ctx context.Context, args healthcheckArgs) error {
	if len(args.URL) >= len("cmd://") && strings.EqualFold(args.URL[:len("cmd://")], "cmd://") {
		return checkCommand(ctx, args.URL[len("cmd://"):])
	}
	endpoint, err := url.Parse(args.URL)
	if err != nil {
		return fmt.Errorf("parsing URL: %w", err)
	}

	switch strings.ToLower(endpoint.Scheme) {
	case "file":
		return checkFile(args)
	case "tcp":
		return checkTCP(ctx, args)
	case "tcpl":
		return checkListener(args, "tcp")
	case "udpl":
		return checkListener(args, "udp")
	case "process":
		return checkProcess(args)
	case "http", "https":
		return checkHTTP(ctx, args)
	default:
		return fmt.Errorf("unsupported URL protocol %q; use cmd, file, http, https, tcp, tcpl, udpl, or process", endpoint.Scheme)
	}
}

func checkEndpoints(endpoints []healthcheckArgs) []error {
	results := make([]error, len(endpoints))
	var checks sync.WaitGroup
	for i, endpoint := range endpoints {
		checks.Add(1)
		go func() {
			defer checks.Done()
			results[i] = checkEndpoint(endpoint)
		}()
	}
	checks.Wait()
	return results
}

func main() {
	var args commandArgs
	parser, parserErr := arg.NewParser(arg.Config{}, &args)
	if parserErr != nil {
		// nolint:errcheck
		_, _ = fmt.Fprintf(os.Stderr, "Error configuring healthcheck arguments: %v\n", parserErr)
		os.Exit(1)
	}
	parseErr := parser.Parse(os.Args[1:])
	if errors.Is(parseErr, arg.ErrHelp) {
		parser.WriteHelp(os.Stdout)
		return
	}

	if err := touchLogFile(); err != nil {
		// nolint:errcheck
		_ = printLog(os.Stderr, "ERROR", "%v", err)
		os.Exit(1)
	}
	if parseErr != nil {
		log("ERROR", "Error parsing healthcheck arguments: %v\n", parseErr)
		os.Exit(1)
	}

	failed := false
	for i, err := range checkEndpoints(args.Endpoints) {
		if err != nil {
			log("ERROR", "Endpoint %d health check failed: %v\n", i+1, err)
			failed = true
		}
	}
	if failed {
		os.Exit(1)
	}

	log("INFO", "Success")
}
