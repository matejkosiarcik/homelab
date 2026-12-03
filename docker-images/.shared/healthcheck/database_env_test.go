package main

import (
	"encoding/json"
	"fmt"
	"net/url"
	"os"
	"strings"
	"testing"
)

func TestDatabaseProbeEnvironmentExpansion(t *testing.T) {
	t.Setenv("PROBE_MISSING_742381", "")
	if err := os.Unsetenv("PROBE_MISSING_742381"); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PROBE_DB_ADDRESS", "127.0.0.1:1234")
	t.Setenv("PROBE_DB_NAME", "example")
	t.Setenv("PROBE_FIELD_VALUE", "value")
	t.Setenv("PROBE_EMPTY_VALUE", "")
	t.Setenv("PROBE_NESTED_VALUE", "${PROBE_FIELD_VALUE}")
	t.Setenv("PROBE_SECRET_VALUE", "p@ss:/?#%${PROBE_FIELD_VALUE}")

	for _, scheme := range []string{"postgres", "postgresql", "redis", "rediss", "mysql", "mariadb", "mongodb", "s3", "sqlite"} {
		t.Run(scheme, func(t *testing.T) {
			endpointURL := scheme + "://${PROBE_DB_ADDRESS}/${PROBE_DB_NAME}"
			wantURL := scheme + "://127.0.0.1:1234/example"
			if scheme == "sqlite" {
				endpointURL = "sqlite:///tmp/${PROBE_DB_NAME}"
				wantURL = "sqlite:///tmp/example"
			}
			encoded, err := json.Marshal(map[string]string{"url": endpointURL, "username": "${PROBE_FIELD_VALUE}"})
			if err != nil {
				t.Fatal(err)
			}
			var endpoint healthcheckArgs
			if err := endpoint.UnmarshalText(encoded); err != nil {
				t.Fatal(err)
			}
			if endpoint.URL != wantURL || endpoint.Username != "value" {
				t.Errorf("unexpected expansion: URL = %q, username = %q", endpoint.URL, endpoint.Username)
			}
		})
	}

	fields := []string{"username", "password", "mongoAuthSource", "mongoAuthMechanism", "s3Region", "s3SessionToken", "timeout", "tlsServerCACert", "tlsClientCert", "tlsClientKey"}
	for _, field := range fields {
		t.Run(field, func(t *testing.T) {
			var endpoint healthcheckArgs
			input := fmt.Sprintf("url: 'mongodb://localhost/test'\n%s: '${PROBE_MISSING_742381:-default}-${PROBE_EMPTY_VALUE:-empty}-${PROBE_FIELD_VALUE}-${PROBE_NESTED_VALUE}'\n", field)
			if err := endpoint.UnmarshalText([]byte(input)); err != nil {
				t.Fatal(err)
			}
			encoded, err := json.Marshal(endpoint)
			if err != nil {
				t.Fatal(err)
			}
			var got map[string]any
			if err := json.Unmarshal(encoded, &got); err != nil {
				t.Fatal(err)
			}
			if got[field] != "default-empty-value-${PROBE_FIELD_VALUE}" {
				t.Errorf("%s was not expanded literally", field)
			}
			input = fmt.Sprintf("url: 'mongodb://localhost/test'\n%s: '${PROBE_MISSING_742381}'\n", field)
			if err := endpoint.UnmarshalText([]byte(input)); err == nil || !strings.Contains(err.Error(), field) || !strings.Contains(err.Error(), "PROBE_MISSING_742381") {
				t.Errorf("missing variable for %s: %v", field, err)
			}
		})
	}

	var endpoint healthcheckArgs
	if err := endpoint.UnmarshalText([]byte(`{"url":"redis://localhost","password":"${PROBE_SECRET_VALUE}"}`)); err != nil {
		t.Fatal(err)
	}
	parsed, err := url.Parse(endpoint.URL)
	if err != nil {
		t.Fatal(err)
	}
	_, password, err := probeCredentials(parsed, endpoint)
	if err != nil || password != "p@ss:/?#%${PROBE_FIELD_VALUE}" {
		t.Error("password expansion did not preserve the exact credential")
	}
}

func TestDatabaseProbeEnvironmentExpansionIsolation(t *testing.T) {
	t.Setenv("PROBE_MISSING_742381", "")
	if err := os.Unsetenv("PROBE_MISSING_742381"); err != nil {
		t.Fatal(err)
	}
	var endpoint healthcheckArgs
	if err := endpoint.UnmarshalText([]byte(`{"url":"http://localhost","tlsServerCACert":"${PROBE_MISSING_742381}"}`)); err != nil {
		t.Fatal(err)
	}
	if endpoint.TLSServerCACert != "${PROBE_MISSING_742381}" {
		t.Fatal("non-database fields were expanded")
	}
	endpoint = healthcheckArgs{URL: "existing"}
	if err := endpoint.UnmarshalText([]byte(`{"url":"redis://localhost","password":"${PROBE_MISSING_742381}"}`)); err == nil {
		t.Fatal("missing variable passed")
	}
	if endpoint.URL != "existing" || endpoint.Password != "" {
		t.Fatal("failed expansion changed the existing endpoint")
	}
}

func TestRemovedEnvironmentFields(t *testing.T) {
	for _, field := range []string{"usernameEnv", "passwordEnv", "basicAuthUsernameEnv", "basicAuthPasswordEnv", "s3SessionTokenEnv"} {
		for _, input := range []string{
			fmt.Sprintf(`{"url":"http://localhost","%s":"OLD_VAR"}`, field),
			fmt.Sprintf("url: 'http://localhost'\n%s: OLD_VAR\n", field),
		} {
			var endpoint healthcheckArgs
			if err := endpoint.UnmarshalText([]byte(input)); err == nil {
				t.Errorf("removed field %s was accepted", field)
			}
		}
	}
}
