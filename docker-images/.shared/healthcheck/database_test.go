package main

import (
	"bufio"
	"bytes"
	"crypto/sha1"
	"crypto/tls"
	"database/sql"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5/pgproto3"
)

func TestSQLiteProbe(t *testing.T) {
	path := filepath.Join(t.TempDir(), "test database.sqlite")
	fileURL := (&url.URL{Scheme: "sqlite", Path: path}).String()
	if err := checkEndpoint(healthcheckArgs{URL: fileURL}); err == nil {
		t.Fatal("missing database passed")
	}
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Fatal("probe created a missing database")
	}
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec("CREATE TABLE test (id INTEGER)"); err != nil {
		t.Fatal(err)
	}
	_ = db.Close()
	if err := checkEndpoint(healthcheckArgs{URL: fileURL}); err != nil {
		t.Fatalf("valid database: %v", err)
	}
	t.Setenv("PROBE_SQLITE_URL", fileURL)
	var expanded healthcheckArgs
	if err := expanded.UnmarshalText([]byte(`{"url":"${PROBE_SQLITE_URL}"}`)); err != nil {
		t.Fatal(err)
	}
	if err := checkEndpoint(expanded); err != nil {
		t.Fatalf("SQLite URL from environment: %v", err)
	}
	if err := os.WriteFile(path, []byte("not a database"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := checkEndpoint(healthcheckArgs{URL: fileURL}); err == nil {
		t.Fatal("corrupt database passed")
	}
}

func TestS3Probe(t *testing.T) {
	t.Setenv("PROBE_ACCESS", "access")
	t.Setenv("PROBE_SECRET", "secret")
	t.Setenv("PROBE_TOKEN", "token+/#: 'x'")
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != "HEAD" || r.URL.Path != "/my-bucket" || !strings.Contains(r.Header.Get("Authorization"), "Credential=access/") || r.Header.Get("X-Amz-Security-Token") != "token+/#: 'x'" {
			w.WriteHeader(http.StatusForbidden)
			return
		}
		w.WriteHeader(http.StatusOK)
	}))
	defer server.Close()
	endpoint := healthcheckArgs{URL: "s3://" + strings.TrimPrefix(server.URL, "https://") + "/my-bucket", Insecure: true, Username: "access", Password: "secret", S3SessionToken: "token+/#: 'x'"}
	if err := checkEndpoint(endpoint); err != nil {
		t.Fatalf("signed TLS request: %v", err)
	}
	var expanded healthcheckArgs
	input := fmt.Sprintf("{url: %q, insecure: true, username: '${PROBE_ACCESS}', password: '${PROBE_SECRET}', s3SessionToken: '${PROBE_TOKEN}'}", endpoint.URL)
	if err := expanded.UnmarshalText([]byte(input)); err != nil {
		t.Fatal(err)
	}
	if err := checkEndpoint(expanded); err != nil {
		t.Fatalf("expanded S3 session token: %v", err)
	}
	endpoint.Insecure = false
	endpoint.TLS = true
	if err := checkEndpoint(endpoint); err == nil {
		t.Fatal("untrusted server certificate passed")
	}
	endpoint.Insecure = true
	endpoint.URL = strings.Replace(endpoint.URL, "my-bucket", "wrong-bucket", 1)
	if err := checkEndpoint(endpoint); err == nil {
		t.Fatal("failed S3 response passed")
	}
}

func TestRedisProbeTLSAndAuthentication(t *testing.T) {
	certs := newMutualTLSCredentials(t)
	listener, err := tls.Listen("tcp", "127.0.0.1:0", &tls.Config{Certificates: []tls.Certificate{certs.serverCertificate}, ClientAuth: tls.RequireAndVerifyClientCert, ClientCAs: certs.clientCAs})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = listener.Close() }()
	go func() {
		for {
			connection, err := listener.Accept()
			if err != nil {
				return
			}
			go serveRedisProbe(connection)
		}
	}()
	t.Setenv("PROBE_REDIS_PASSWORD", "correct")
	args := healthcheckArgs{URL: "rediss://" + listener.Addr().String() + "/2", TLSServerCACert: certs.caCertificatePath, TLSClientCert: certs.clientCertificatePath, TLSClientKey: certs.clientKeyPath, Password: "correct"}
	if err := checkEndpoint(args); err != nil {
		t.Fatalf("authenticated TLS Redis probe: %v", err)
	}
	t.Setenv("PROBE_REDIS_ADDRESS", listener.Addr().String())
	t.Setenv("PROBE_REDIS_CA", certs.caCertificatePath)
	t.Setenv("PROBE_REDIS_CLIENT_CERT", certs.clientCertificatePath)
	t.Setenv("PROBE_REDIS_CLIENT_KEY", certs.clientKeyPath)
	var expanded healthcheckArgs
	if err := expanded.UnmarshalText([]byte(`{"url":"rediss://${PROBE_REDIS_ADDRESS}/2","password":"${PROBE_REDIS_PASSWORD}","tlsServerCACert":"${PROBE_REDIS_CA}","tlsClientCert":"${PROBE_REDIS_CLIENT_CERT}","tlsClientKey":"${PROBE_REDIS_CLIENT_KEY}","timeout":"${PROBE_REDIS_TIMEOUT:-2s}"}`)); err != nil {
		t.Fatal(err)
	}
	if err := checkEndpoint(expanded); err != nil {
		t.Fatalf("Redis probe using expanded settings: %v", err)
	}
	args.Password = "wrong"
	if err := checkEndpoint(args); err == nil {
		t.Fatal("wrong Redis password passed")
	}
}

func serveRedisProbe(connection net.Conn) {
	defer func() { _ = connection.Close() }()
	reader := bufio.NewReader(connection)
	for {
		line, err := reader.ReadString('\n')
		if err != nil || !strings.HasPrefix(line, "*") {
			return
		}
		count, err := strconv.Atoi(strings.TrimSpace(line[1:]))
		if err != nil {
			return
		}
		var command []string
		for range count {
			line, err := reader.ReadString('\n')
			if err != nil || !strings.HasPrefix(line, "$") {
				return
			}
			size, err := strconv.Atoi(strings.TrimSpace(line[1:]))
			if err != nil || size < 0 || size > 4096 {
				return
			}
			value := make([]byte, size+2)
			if _, err := io.ReadFull(reader, value); err != nil {
				return
			}
			command = append(command, string(value[:size]))
		}
		if len(command) == 0 {
			return
		}
		response := "+OK\r\n"
		switch strings.ToUpper(command[0]) {
		case "HELLO":
			response = "-ERR unknown command\r\n"
		case "AUTH":
			if command[len(command)-1] != "correct" {
				response = "-WRONGPASS invalid password\r\n"
			}
		case "SELECT":
			if len(command) != 2 || command[1] != "2" {
				response = "-ERR invalid database\r\n"
			}
		case "PING":
			response = "+PONG\r\n"
		}
		if _, err := fmt.Fprint(connection, response); err != nil {
			return
		}
	}
}

func TestDatabaseProbeValidation(t *testing.T) {
	for _, endpoint := range []string{
		"postgres://example.org/db", "mysql://example.org/db", "mariadb://example.org/db", "redis://example.org/0", "s3://example.org/bucket",
		"sqlite://localhost/tmp/test.db", "redis://localhost/not-a-number", "s3://localhost/", "postgres://localhost/db?sslmode=disable", "mysql://localhost/a/b",
	} {
		if err := checkEndpoint(healthcheckArgs{URL: endpoint}); err == nil {
			t.Errorf("invalid endpoint %q passed", endpoint)
		}
	}
	for _, endpoint := range []string{"postgres://127.0.0.1:1/db", "mysql://127.0.0.1:1/db", "mariadb://127.0.0.1:1/db"} {
		if err := checkEndpoint(healthcheckArgs{URL: endpoint}); err == nil {
			t.Errorf("unavailable endpoint %q passed", endpoint)
		}
	}
}

func TestPostgresProbeTLSAndAuthentication(t *testing.T) {
	certs := newMutualTLSCredentials(t)
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = listener.Close() }()
	go func() {
		for {
			connection, err := listener.Accept()
			if err != nil {
				return
			}
			go servePostgresProbe(connection, certs)
		}
	}()
	t.Setenv("PROBE_POSTGRES_PASSWORD", "correct")
	args := healthcheckArgs{URL: "postgres://" + listener.Addr().String() + "/database", Username: "test", Password: "correct", TLSServerCACert: certs.caCertificatePath, TLSClientCert: certs.clientCertificatePath, TLSClientKey: certs.clientKeyPath}
	if err := checkEndpoint(args); err != nil {
		t.Fatalf("authenticated TLS PostgreSQL probe: %v", err)
	}
	args.Password = "wrong"
	if err := checkEndpoint(args); err == nil {
		t.Fatal("wrong PostgreSQL password passed")
	}
}

func servePostgresProbe(raw net.Conn, certs mutualTLSCredentials) {
	defer func() { _ = raw.Close() }()
	backend := pgproto3.NewBackend(raw, raw)
	message, err := backend.ReceiveStartupMessage()
	if err != nil {
		return
	}
	if _, ok := message.(*pgproto3.SSLRequest); !ok {
		return
	}
	if _, err := raw.Write([]byte("S")); err != nil {
		return
	}
	connection := tls.Server(raw, &tls.Config{Certificates: []tls.Certificate{certs.serverCertificate}, ClientAuth: tls.RequireAndVerifyClientCert, ClientCAs: certs.clientCAs})
	backend = pgproto3.NewBackend(connection, connection)
	message, err = backend.ReceiveStartupMessage()
	startup, ok := message.(*pgproto3.StartupMessage)
	if err != nil || !ok || startup.Parameters["user"] != "test" || startup.Parameters["database"] != "database" {
		return
	}
	backend.Send(&pgproto3.AuthenticationCleartextPassword{})
	_ = backend.SetAuthType(pgproto3.AuthTypeCleartextPassword)
	if err := backend.Flush(); err != nil {
		return
	}
	message, err = backend.Receive()
	password, ok := message.(*pgproto3.PasswordMessage)
	if err != nil || !ok || password.Password != "correct" {
		backend.Send(&pgproto3.ErrorResponse{Severity: "FATAL", Code: "28P01", Message: "authentication failed"})
		_ = backend.Flush()
		return
	}
	backend.Send(&pgproto3.AuthenticationOk{})
	backend.Send(&pgproto3.ReadyForQuery{TxStatus: 'I'})
	if err := backend.Flush(); err != nil {
		return
	}
	message, err = backend.Receive()
	if _, ok := message.(*pgproto3.Query); err != nil || !ok {
		return
	}
	backend.Send(&pgproto3.EmptyQueryResponse{})
	backend.Send(&pgproto3.ReadyForQuery{TxStatus: 'I'})
	_ = backend.Flush()
}

func TestMySQLProbeTLSAndAuthentication(t *testing.T) {
	certs := newMutualTLSCredentials(t)
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = listener.Close() }()
	go func() {
		for {
			connection, err := listener.Accept()
			if err != nil {
				return
			}
			go serveMySQLProbe(connection, certs)
		}
	}()
	for _, scheme := range []string{"mysql", "mariadb"} {
		t.Run(scheme, func(t *testing.T) {
			args := healthcheckArgs{URL: scheme + "://" + listener.Addr().String() + "/database", Username: "test", Password: "correct", TLSServerCACert: certs.caCertificatePath, TLSClientCert: certs.clientCertificatePath, TLSClientKey: certs.clientKeyPath}
			if err := checkEndpoint(args); err != nil {
				t.Fatalf("authenticated TLS probe: %v", err)
			}
			args.Password = "wrong"
			if err := checkEndpoint(args); err == nil {
				t.Fatal("wrong password passed")
			}
		})
	}
}

func readMySQLPacket(reader io.Reader) ([]byte, error) {
	header := make([]byte, 4)
	if _, err := io.ReadFull(reader, header); err != nil {
		return nil, err
	}
	size := int(header[0]) | int(header[1])<<8 | int(header[2])<<16
	if size > 65536 {
		return nil, fmt.Errorf("packet too large")
	}
	payload := make([]byte, size)
	_, err := io.ReadFull(reader, payload)
	return payload, err
}

func writeMySQLPacket(writer io.Writer, sequence byte, payload []byte) error {
	header := []byte{byte(len(payload)), byte(len(payload) >> 8), byte(len(payload) >> 16), sequence}
	_, err := writer.Write(append(header, payload...))
	return err
}

func serveMySQLProbe(raw net.Conn, certs mutualTLSCredentials) {
	defer func() { _ = raw.Close() }()
	const capabilities uint32 = 0x000aaa0d
	salt := []byte("12345678901234567890")
	var handshake bytes.Buffer
	handshake.WriteByte(10)
	handshake.WriteString("8.0.36\x00")
	_ = binary.Write(&handshake, binary.LittleEndian, uint32(1))
	handshake.Write(salt[:8])
	handshake.WriteByte(0)
	_ = binary.Write(&handshake, binary.LittleEndian, uint16(capabilities&0xffff))
	handshake.WriteByte(45)
	_ = binary.Write(&handshake, binary.LittleEndian, uint16(2))
	_ = binary.Write(&handshake, binary.LittleEndian, uint16(capabilities>>16))
	handshake.WriteByte(21)
	handshake.Write(make([]byte, 10))
	handshake.Write(salt[8:])
	handshake.WriteByte(0)
	handshake.WriteString("mysql_native_password\x00")
	if writeMySQLPacket(raw, 0, handshake.Bytes()) != nil {
		return
	}
	sslRequest, err := readMySQLPacket(raw)
	if err != nil || len(sslRequest) != 32 || binary.LittleEndian.Uint32(sslRequest)&0x800 == 0 {
		return
	}
	connection := tls.Server(raw, &tls.Config{Certificates: []tls.Certificate{certs.serverCertificate}, ClientAuth: tls.RequireAndVerifyClientCert, ClientCAs: certs.clientCAs})
	response, err := readMySQLPacket(connection)
	if err != nil || len(response) < 34 {
		return
	}
	fields := response[32:]
	userEnd := bytes.IndexByte(fields, 0)
	if userEnd < 0 || string(fields[:userEnd]) != "test" || len(fields) <= userEnd+1 {
		return
	}
	authLength := int(fields[userEnd+1])
	if len(fields) < userEnd+2+authLength {
		return
	}
	auth := fields[userEnd+2 : userEnd+2+authLength]
	first := sha1.Sum([]byte("correct"))
	second := sha1.Sum(first[:])
	challenge := sha1.Sum(append(salt, second[:]...))
	for i := range first {
		first[i] ^= challenge[i]
	}
	if !bytes.Equal(auth, first[:]) {
		_ = writeMySQLPacket(connection, 3, []byte("\xff\x15\x04#28000access denied"))
		return
	}
	if writeMySQLPacket(connection, 3, []byte{0, 0, 0, 2, 0, 0, 0}) != nil {
		return
	}
	command, err := readMySQLPacket(connection)
	if err != nil || len(command) != 1 || command[0] != 0x0e {
		return
	}
	_ = writeMySQLPacket(connection, 1, []byte{0, 0, 0, 2, 0, 0, 0})
}
