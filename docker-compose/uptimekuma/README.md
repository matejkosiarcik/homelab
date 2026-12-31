# Uptime Kuma

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/uptimekuma.png)

Uptime Kuma runs the monitoring dashboard and checks configured through its web interface.
The application stores monitor settings and history in `app-data/app/data`, mounted at `/app/data`.
Nginx forwards requests to port 3001.

## Docs

- Docs: <https://github.com/louislam/uptime-kuma/wiki>
- GitHub: <https://github.com/louislam/uptime-kuma>
- DockerHub: <https://hub.docker.com/r/louislam/uptime-kuma>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup admin _username_ and _password_
- Setup monitoring for itself and gatus
- Settings setup:
    - Setup timezone
    - Setup Primary Base URL
    - Disallow automatic updates
    - Setup notifications (Ntfy and Gotify)
    - Modify data persistancy interval
- Setup status page `dashboard`
- Setup API key
