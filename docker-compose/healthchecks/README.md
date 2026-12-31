# Healthchecks.io

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/healthchecks.png)

Healthchecks monitors scheduled jobs through incoming pings.
The setup service initializes the application and SQLite stores check state in `app-data/app/data/database.db`.
Registration is closed in production and open in development.

The configured site URL determines the links that Healthchecks generates for the instance.

The setup entrypoint checks the syntax of its generated JSON configuration before starting.

## Docs

- Docs:
    - General: <https://healthchecks.io/docs/self_hosted_docker>
    - Server configuration: <https://healthchecks.io/docs/self_hosted_configuration>
    - Running in Docker: <https://healthchecks.io/docs/self_hosted_docker>
- GitHub: <https://github.com/healthchecks/healthchecks>
- DockerHub: <https://hub.docker.com/r/healthchecks/healthchecks>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Create admin `matej@matejhome.com` account
    - Turn on password authentication
    - Disable email reminders
- Configure admin notifications: ntfy & gotify
    - `https://ntfy.matejhome.com` + topic + access-token
    - `https://gotify.matejhome.com` + token
- Generate api-key / api-key (readonly) / ping-key and save it in Vaultwarden
- Run script to create all healthchecks
- Create non-admin `homelab-test@matejhome.com` account
    - Turn on password authentication
    - Disable email reminders
