# Homepage

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/homepage.png)

Homepage presents the homelab dashboard with links and service widgets.
The main application serves the dashboard on port 3000.
A separate widgets service reads its credentials from `app-secrets/widgets.env`.

The allowed hosts include the instance domain and `app:3000`.
Development requests use port 8443 on the instance domain.

The entrypoint checks the syntax of the managed YAML configuration before starting Homepage.

## Docs

- Homepage: <https://gethomepage.dev>
    - Widgets guide: <https://gethomepage.dev/widgets>
- GitHub: <https://github.com/gethomepage/homepage>
- GHCR registry: <https://github.com/gethomepage/homepage/pkgs/container/homepage>

## Secrets

Generate the following values and store them in SOPS:

- `app.secret_key`: `openssl rand -base64 32`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
