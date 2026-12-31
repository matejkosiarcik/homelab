# Open WebUI

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/openwebui.png)

Open WebUI serves the chat interface on port 8080 behind Nginx.
The application runs in offline mode and takes its allowed browser origin from the instance URL.
The model server runs separately from this stack.

Application data persists in `app-data/app/data`.
The application reads its signing key from `WEBUI_SECRET_KEY`.

## Docs

- Homepage: <https://openwebui.com>
- Docs: <https://docs.openwebui.com>
- GitHub: <https://github.com/open-webui/open-webui>
- DockerHub: <https://hub.docker.com/r/openwebui/open-webui>
- GHCR registry: <https://github.com/open-webui/open-webui/pkgs/container/open-webui> <!-- Frequent 502 errors --> <!-- markdown-link-check-disable-line -->

## Secrets

Generate the following values and store them in SOPS:

- `app.secret_key`: `openssl rand -hex 16`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Create admin account `matej@matejhome.com`
- Create user accounts: `homelab-viewer@matejhome.com`
