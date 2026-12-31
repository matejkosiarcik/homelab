# Dozzle server

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/dozzle.png)

Dozzle aggregates logs from the configured Odroid and Raspberry Pi agents over TCP port 7007.
The server uses the simple authentication provider and disables container actions.

The browser connects to the central server through Nginx.
Each [Dozzle agent](../dozzleagent/README.md) handles Docker access on its own host.

The entrypoint checks the syntax of the mounted users YAML file before starting Dozzle.

## Docs

- Homepage: <https://dozzle.dev>
- Docs: <https://dozzle.dev/guide/what-is-dozzle>
    - Getting started: <https://dozzle.dev/guide/getting-started>
    - Healthcheck: <https://dozzle.dev/guide/healthcheck>
    - Agent mode: <https://dozzle.dev/guide/agent>
    - Authentication: <https://dozzle.dev/guide/authentication>
- GitHub: <https://github.com/amir20/dozzle>
- DockerHub: <https://hub.docker.com/r/amir20/dozzle>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
