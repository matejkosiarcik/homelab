# PruneMate Agent

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/prunemate-agent.png)

The agent exposes a restricted Docker API to [PruneMate](../prunemate/README.md) on TCP port 2376 using mutual TLS.
SockGuard allows only the inventory and prune endpoints needed by PruneMate, and connects to the Docker socket proxy using a separate mutual TLS connection.
Nginx serves the status page and authenticated SockGuard metrics.
The file server provides the PruneMate agent favicon.

## Docs

- [PruneMate](https://github.com/anoniemerd/PruneMate)

## Secrets

Add the base64-encoded PEM values `client_ca`, `client_cert`, `client_key`, `server_ca`, `server_cert`, and `server_key`
under `prunemate.agent`.
The agents share the server certificate and key, and the server certificate contains all four agent domains as DNS subject
alternative names.
PruneMate uses the client certificate and key to connect to the agents, and the agents use the client CA to verify it.
The client certificate has the common name `prunemate-agent-app`.

Run the following script with OpenSSL to create separate client and server identities.
The script prints YAML containing the encoded values to merge into the appropriate SOPS secrets files.
Preserve the other values already present in those sections.
The output contains private keys, so handle it as secret material.
The temporary files, including the CA private keys, are removed afterward.
Rerunning the script creates new CAs and certificates, so update the secret values and all affected instances together
when rotating them.
Because all agents share a server key, compromise of one agent exposes the server identity used by all agents.

```sh
sh docker-compose/prunemate-agent/secrets.sh
```

Add `metrics.prometheus_user` under each of `prunemate_agent_odroid_h3`, `prunemate_agent_odroid_h4_ultra`, `prunemate_agent_raspberry_pi_4b_2g`, and `prunemate_agent_raspberry_pi_4b_4g`.

## Before initial installation

- Follow the general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Verify the remote hosts are connected in PruneMate
