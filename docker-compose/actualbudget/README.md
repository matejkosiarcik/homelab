# ActualBudget

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/actualbudget.png)

Actual Budget clients use the same HTTPS address for the web interface and budget synchronization.
Nginx forwards requests to the sync server on port 5006.
The server stores its data in `app-data/app/data`, mounted at `/homelab/data`.

## Docs

- Homepage: <https://actualbudget.org>
- <!-- textlint-disable -->
  Install guide: <https://actualbudget.org/docs/install/docker>
  <!-- textlint-enable -->
- GitHub: <https://github.com/actualbudget/actual>
- DockerHub: <https://hub.docker.com/r/actualbudget/actual-server>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup main password
- Change display date, start day of week
- Enable end-to-end encryption and copy key to Vaultwarden
- Copy SyncID to Vaultwarden
