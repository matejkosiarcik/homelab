package main

import (
	"bytes"
	"crypto/tls"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"strings"
	"testing"

	"github.com/xdg-go/scram"
	"go.mongodb.org/mongo-driver/v2/bson"
)

func TestMongoDBProbe(t *testing.T) {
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
			go serveMongoProbe(connection, true)
		}
	}()
	t.Setenv("PROBE_MONGO_PASSWORD", "correct")
	args := healthcheckArgs{
		URL: "mongodb://" + listener.Addr().String() + "/unifi", Username: "test", PasswordEnv: "PROBE_MONGO_PASSWORD",
		MongoAuthSource: "admin", TLSServerCACert: certs.caCertificatePath, TLSClientCert: certs.clientCertificatePath, TLSClientKey: certs.clientKeyPath, Timeout: "2s",
	}
	if err := checkEndpoint(args); err != nil {
		t.Fatalf("authenticated MongoDB TLS probe: %v", err)
	}
	args.URL = "mongodb://" + listener.Addr().String()
	args.MongoAuthSource = ""
	if err := checkEndpoint(args); err != nil {
		t.Fatalf("default admin authentication source: %v", err)
	}
	args.URL += "/unifi"
	args.MongoAuthSource = "admin"
	t.Setenv("PROBE_MONGO_PASSWORD", "incorrect")
	if err := checkEndpoint(args); err == nil {
		t.Fatal("incorrect MongoDB password passed")
	}
	t.Setenv("PROBE_MONGO_PASSWORD", "correct")
	args.MongoAuthSource = "unifi"
	if err := checkEndpoint(args); err == nil {
		t.Fatal("incorrect authentication source passed")
	}
	args.MongoAuthSource = ""
	args.MongoAuthMechanism = "MONGODB-X509"
	args.PasswordEnv = ""
	if err := checkEndpoint(args); err != nil {
		t.Fatalf("MongoDB X.509 authentication: %v", err)
	}
	args.MongoAuthMechanism = ""
	args.MongoAuthSource = "admin"
	args.PasswordEnv = "PROBE_MONGO_PASSWORD"
	args.TLSServerCACert = ""
	if err := checkEndpoint(args); err == nil {
		t.Fatal("untrusted MongoDB TLS certificate passed")
	}
}

func TestMongoDBProbeWithoutAuthentication(t *testing.T) {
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
			go serveMongoProbe(connection, false)
		}
	}()
	if err := checkEndpoint(healthcheckArgs{URL: "mongodb://" + listener.Addr().String(), Timeout: "2s"}); err != nil {
		t.Fatalf("MongoDB without authentication: %v", err)
	}
}

func TestMongoDBProbeValidation(t *testing.T) {
	for _, args := range []healthcheckArgs{
		{URL: "mongodb://example.org/database"},
		{URL: "mongodb://localhost/db?authSource=admin"},
		{URL: "mongodb://localhost/db", MongoAuthMechanism: "invalid"},
		{URL: "mongodb://localhost/db", MongoAuthMechanism: "MONGODB-X509"},
	} {
		if err := checkEndpoint(args); err == nil {
			t.Errorf("invalid endpoint %q passed", args.URL)
		}
	}
}

func serveMongoProbe(connection net.Conn, requireAuth bool) {
	defer func() { _ = connection.Close() }()
	server, err := scram.SHA256.NewServer(func(username string) (scram.StoredCredentials, error) {
		if username != "test" {
			return scram.StoredCredentials{}, fmt.Errorf("unknown user")
		}
		client, err := scram.SHA256.NewClient(username, "correct", "")
		if err != nil {
			return scram.StoredCredentials{}, err
		}
		return client.GetStoredCredentialsWithError(scram.KeyFactors{Salt: "0123456789abcdef", Iters: 4096})
	})
	if err != nil {
		return
	}
	conversation := server.NewConversation()
	authenticated := !requireAuth
	for {
		header := make([]byte, 16)
		if _, err := io.ReadFull(connection, header); err != nil {
			return
		}
		length := int(binary.LittleEndian.Uint32(header[:4]))
		if length < 16 || length > 1024*1024 {
			return
		}
		body := make([]byte, length-16)
		if _, err := io.ReadFull(connection, body); err != nil {
			return
		}
		requestID := binary.LittleEndian.Uint32(header[4:8])
		opcode := binary.LittleEndian.Uint32(header[12:16])
		var document bson.Raw
		switch opcode {
		case 2004:
			if len(body) < 13 {
				return
			}
			namespaceEnd := bytes.IndexByte(body[4:], 0)
			if namespaceEnd < 0 || len(body) < 4+namespaceEnd+1+8 {
				return
			}
			document = bson.Raw(body[4+namespaceEnd+1+8:])
		case 2013:
			if len(body) < 6 || body[4] != 0 {
				return
			}
			document = bson.Raw(body[5:])
		default:
			return
		}
		if err := document.Validate(); err != nil {
			return
		}
		response := bson.D{{Key: "ok", Value: 1.0}}
		switch {
		case document.Lookup("isMaster").Type != 0 || document.Lookup("ismaster").Type != 0 || document.Lookup("hello").Type != 0:
			response = append(response, bson.E{Key: "isWritablePrimary", Value: true}, bson.E{Key: "ismaster", Value: true}, bson.E{Key: "minWireVersion", Value: 0}, bson.E{Key: "maxWireVersion", Value: 17}, bson.E{Key: "saslSupportedMechs", Value: bson.A{"SCRAM-SHA-256"}})
		case document.Lookup("saslStart").Type != 0 || document.Lookup("saslContinue").Type != 0:
			_, payload, ok := document.Lookup("payload").BinaryOK()
			database, _ := document.Lookup("$db").StringValueOK()
			if !ok || database != "admin" {
				response = bson.D{{Key: "ok", Value: 0.0}, {Key: "code", Value: 18}, {Key: "errmsg", Value: "authentication failed"}}
				break
			}
			challenge, stepErr := conversation.Step(string(payload))
			if stepErr != nil {
				response = bson.D{{Key: "ok", Value: 0.0}, {Key: "code", Value: 18}, {Key: "errmsg", Value: "authentication failed"}}
				break
			}
			authenticated = conversation.Done() && conversation.Valid()
			response = append(response, bson.E{Key: "conversationId", Value: int32(1)}, bson.E{Key: "done", Value: conversation.Done()}, bson.E{Key: "payload", Value: bson.Binary{Data: []byte(challenge)}})
		case document.Lookup("authenticate").Type != 0:
			mechanism, _ := document.Lookup("mechanism").StringValueOK()
			database, _ := document.Lookup("$db").StringValueOK()
			if mechanism != "MONGODB-X509" || database != "$external" {
				response = bson.D{{Key: "ok", Value: 0.0}, {Key: "code", Value: 18}, {Key: "errmsg", Value: "authentication failed"}}
			} else {
				authenticated = true
			}
		case document.Lookup("ping").Type != 0:
			if !authenticated {
				response = bson.D{{Key: "ok", Value: 0.0}, {Key: "code", Value: 13}, {Key: "errmsg", Value: "unauthorized"}}
			}
		default:
			return
		}
		encoded, err := bson.Marshal(response)
		if err != nil {
			return
		}
		var responseBody []byte
		responseOpcode := uint32(2013)
		if opcode == 2004 {
			responseOpcode = 1
			responseBody = make([]byte, 20)
			binary.LittleEndian.PutUint32(responseBody[16:20], 1)
		} else {
			responseBody = make([]byte, 5)
		}
		responseBody = append(responseBody, encoded...)
		responseHeader := make([]byte, 16)
		binary.LittleEndian.PutUint32(responseHeader[:4], uint32(16+len(responseBody)))
		binary.LittleEndian.PutUint32(responseHeader[8:12], requestID)
		binary.LittleEndian.PutUint32(responseHeader[12:16], responseOpcode)
		if _, err := connection.Write(append(responseHeader, responseBody...)); err != nil {
			return
		}
	}
}

func TestMongoDBEndpointArgument(t *testing.T) {
	var args healthcheckArgs
	if err := args.UnmarshalText([]byte(`{url: 'mongodb://localhost/unifi', mongoAuthSource: admin, mongoAuthMechanism: SCRAM-SHA-256}`)); err != nil {
		t.Fatal(err)
	}
	if args.MongoAuthSource != "admin" || args.MongoAuthMechanism != "SCRAM-SHA-256" || !strings.HasPrefix(args.URL, "mongodb://") {
		t.Fatalf("unexpected MongoDB configuration: %+v", args)
	}
}
