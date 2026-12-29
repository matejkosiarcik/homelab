# VNC

![diagram](../../docs/diagrams/out/apps/vnc.png)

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
