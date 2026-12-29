# Adventure Log

![adventurelog](../../docs/diagrams/out/apps/adventurelog.png)

## Docs

- Homepage: <https://adventurelog.app>
- Docs: <https://adventurelog.app/docs/intro/adventurelog_overview.html>
    - Install guide: <https://adventurelog.app/docs/install/docker.html>
- GitHub: <https://github.com/seanmorley15/AdventureLog>

Backend:

- GHCR registry: <https://github.com/seanmorley15/AdventureLog/pkgs/container/adventurelog-backend>

Frontend:

- GHCR registry: <https://github.com/seanmorley15/AdventureLog/pkgs/container/adventurelog-frontend>

## Secrets

Generate the following values and store them in SOPS:

- `app.secret_key`: `openssl rand -hex 32`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Temporarily enable registrations
    - Create accounts for `matej`, `monika`, and `homelab-test`
    - Verify emails for each account
