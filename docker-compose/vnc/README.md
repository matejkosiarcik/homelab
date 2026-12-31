# VNC

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/vnc.png)

The browser connects to noVNC through Nginx.
noVNC listens on port 6080 and connects to WayVNC at `app-wayvnc:5900` on the internal network.

In production, WayVNC mounts the host user's runtime directory at `/run/user/${DOCKER_COMPOSE_UID}`
to access the Wayland session.

## Docs

NoVNC:

- GitHub: <https://github.com/bonigarcia/novnc>

WayVNC:

- GitHub: <https://github.com/any1/wayvnc>

## Secrets

Generate the following values and store them in SOPS:

Generate a key pair for the instance's `wayvnc.rsa_private_key` and `wayvnc.rsa_public_key`:

```sh
ssh-keygen -m pem -f './rsa_key.pem' -t rsa -N ''
# base64 <'./rsa_key.pem' | tr -d '\n' | pbcopy
# base64 <'./rsa_key.pem.pub' | tr -d '\n' | pbcopy
```

## Services

- `wayvnc` - attaches to the host Wayland session and controls it (private)
- `novnc` - exposes the browser client which connects to wayvnc (public)

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
