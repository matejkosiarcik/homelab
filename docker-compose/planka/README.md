# Planka

![diagram](../../docs/diagrams/out/apps/planka.png)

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
