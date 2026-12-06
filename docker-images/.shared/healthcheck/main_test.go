package main

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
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
