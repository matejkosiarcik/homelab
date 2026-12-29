# DoneTick

![diagram](../../docs/diagrams/out/apps/donetick.png)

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
