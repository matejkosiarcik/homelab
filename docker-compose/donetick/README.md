# DoneTick

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/donetick.png)

DoneTick keeps tasks and household data in the SQLite database `app-data/app/data/donetick.db`.
Nginx forwards the web interface and API to port 2021.
Production disables signups and development allows new accounts.
The application reads its JWT signing secret from the environment.

## Docs

- Homepage: <https://donetick.com>
- Docs: <https://docs.donetick.com>
    - Install guide: <https://docs.donetick.com/getting-started>
- GitHub: <https://github.com/donetick/donetick>
- DockerHub: <https://hub.docker.com/r/donetick/donetick>

## Secrets

Generate the following values and store them in SOPS:

- `app.jwt_secret`: `openssl rand -base64 32 | base64 | tr -d '\n'`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Register initial users
