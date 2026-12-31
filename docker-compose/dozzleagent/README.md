# Dozzle agent

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/dozzleagent.png)

Each agent identifies its host to the [Dozzle server](../dozzle/README.md) and listens on TCP port 7007.
The agent uses a certificate and private key for the connection.

SockGuard and the Docker socket proxy allow container inspection, log streaming, events and host information.
Nginx serves SockGuard metrics at `/docker-sockguard/metrics`.

## Docs

Look for [dozzle](../dozzle/README.md)

## Secrets

Generate the following values and store them in SOPS:

Use a matching key and certificate for `dozzle.agent.key` and `dozzle.agent.cert`.
Dozzle loads the production pair even in development, so use that same pair for the development agent.

```sh
openssl genpkey -algorithm RSA -out './key.pem' -pkeyopt rsa_keygen_bits:4096
openssl req -new -sha256 -key './key.pem' -out './request.csr' -subj '/C=SK/ST=Slovakia/L=Bratislava/O=Homelab'
openssl x509 -req -sha256 -in './request.csr' -signkey './key.pem' -out './cert.pem' -days 3650
# base64 <key.pem | tr -d '\n' | pbcopy
# base64 <cert.pem | tr -d '\n' | pbcopy
```

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
