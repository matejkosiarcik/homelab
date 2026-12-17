package main

import (
	"context"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func TestCheckHTTPLogsRedirectTarget(t *testing.T) {
	tests := []struct {
		name        string
		newServer   func(http.Handler) *httptest.Server
		insecureTLS bool
	}{
		{
			name:      "http",
			newServer: httptest.NewServer,
		},
		{
			name:        "https",
			newServer:   httptest.NewTLSServer,
			insecureTLS: true,
		},
	}

	logPath := filepath.Join(t.TempDir(), "healthcheck.log")
	originalLogPath := healthcheckLogFile
	healthcheckLogFile = logPath
	t.Cleanup(func() {
		healthcheckLogFile = originalLogPath
	})

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			server := test.newServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
				if request.URL.Path == "/start" {
					http.Redirect(writer, request, "/target", http.StatusMovedPermanently)
					return
				}
				writer.WriteHeader(http.StatusOK)
			}))
			defer server.Close()

			if err := checkHTTP(context.Background(), healthcheckArgs{
				URL:      server.URL + "/start",
				Insecure: test.insecureTLS,
			}); err != nil {
				t.Fatalf("checkHTTP() error = %v", err)
			}

			logContent, err := os.ReadFile(logPath)
			if err != nil {
				t.Fatalf("reading healthcheck log: %v", err)
			}
			expectedTarget := fmt.Sprintf("HTTP redirect to %s/target", server.URL)
			if !strings.Contains(string(logContent), expectedTarget) {
				t.Errorf("healthcheck log does not contain redirect target %q:\n%s", expectedTarget, logContent)
			}
		})
	}
}

func TestLoopbackSubdomainHosts(t *testing.T) {
	for _, host := range []string{"localhost", "bentopdf.localhost", "App.Localhost."} {
		if err := validateNetworkHost(host); err != nil {
			t.Errorf("validateNetworkHost(%q) error = %v", host, err)
		}
	}
	for _, host := range []string{"localhost.example.com", ".localhost", "bad_label.localhost", "-app.localhost"} {
		if err := validateNetworkHost(host); err == nil {
			t.Errorf("validateNetworkHost(%q) unexpectedly succeeded", host)
		}
	}

	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {}))
	defer server.Close()
	_, port, err := net.SplitHostPort(server.Listener.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	lookup := func(context.Context, string, string) ([]netip.Addr, error) {
		t.Fatal("loopback names must not be resolved through DNS")
		return nil, nil
	}
	connection, err := dialAllowedContextWithResolver(context.Background(), "tcp", net.JoinHostPort("bentopdf.localhost", port), lookup)
	if err != nil {
		t.Fatalf("dialing bentopdf.localhost: %v", err)
	}
	connection.Close()
}

func TestResolveLocalHostIPv4MappedAddresses(t *testing.T) {
	lookup := func(context.Context, string, string) ([]netip.Addr, error) {
		return []netip.Addr{
			netip.MustParseAddr("::ffff:127.0.0.1"),
			netip.MustParseAddr("::ffff:10.0.0.10"),
			netip.MustParseAddr("::ffff:8.8.8.8"),
		}, nil
	}
	addresses, err := resolveLocalHost(context.Background(), "apache", lookup)
	if err != nil {
		t.Fatalf("resolveLocalHost() error = %v", err)
	}
	want := []netip.Addr{netip.MustParseAddr("127.0.0.1"), netip.MustParseAddr("10.0.0.10")}
	if !slices.Equal(addresses, want) {
		t.Errorf("resolveLocalHost() = %v, want %v", addresses, want)
	}
	if isAllowedLocalAddress(netip.MustParseAddr("::ffff:8.8.8.8")) {
		t.Error("public IPv4-mapped address unexpectedly allowed")
	}
}
