# Tailscale

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/tailscale.png)

The tailnet service maintains the Tailscale connection and stores node state in `app-data/app/data`.
A separate web service provides the browser interface on port 8088.

Nginx routes `/healthz` and `/metrics` directly to the tailnet service on port 9002.

The tailnet entrypoint checks each versioned `.hujson` file for valid JSON5 syntax before starting Tailscale.

## Docs

- Docs: <https://tailscale.com/docs>
    - <!-- textlint-disable -->
      Docker configuration: <https://tailscale.com/kb/1282/docker>
      <!-- textlint-enable -->
    - Subnet routers: <https://tailscale.com/kb/1019/subnets>
    - Exit nodes: <https://tailscale.com/kb/1103/exit-nodes>
    - Userspace routing: <https://tailscale.com/docs/reference/kernel-vs-userspace-routers>
- GitHub: <https://github.com/tailscale/tailscale>
- DockerHub: <https://hub.docker.com/r/tailscale/tailscale>

## Secrets

Generate the following values and store them in SOPS:

- `app.auth_key` - Tailscale auth key

## Before initial installation

- Make sure the _auth-key_ in secrets is valid and not expired

## After initial installation

- Test connectivity
