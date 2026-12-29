# Tailscale

![diagram](../../docs/diagrams/out/apps/tailscale.png)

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
