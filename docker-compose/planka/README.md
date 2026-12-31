# Planka

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/planka.png)

Planka stores board data in PostgreSQL and mounts `app-data/app/data` at `/app/data` for application files.
The database connection uses TLS with full certificate and host name verification.

Nginx forwards board and API requests to port 1337.
The default administrator credentials come from the application environment.

## Docs

- Homepage: <https://planka.app>
- Docs: <https://docs.planka.cloud>
    - Install guide: <https://docs.planka.cloud/docs/installation/docker/production-version>
    - Backup: <https://docs.planka.cloud/docs/installation/docker/backup-and-restore>
- GitHub: <https://github.com/plankanban/planka>
- GHCR registry: <https://github.com/plankanban/planka/pkgs/container/planka>

## Secrets

Generate the following values and store them in SOPS:

- `app.secret_key`: `openssl rand -hex 64`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
