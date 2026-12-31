# Grafana

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/grafana.png)

Grafana uses the configured external URL for links and requires secure cookies with `SameSite=Strict`.
The application keeps dashboards and settings in `app-data/app/data`.

Prometheus authenticates to the metrics endpoint with HTTP Basic authentication using the `prometheus` account.

## Docs

- Docs: <https://grafana.com/docs>
    - ENV config: <https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana>
- DockerHub: <https://hub.docker.com/r/grafana/grafana>
- GitHub: <https://github.com/grafana/grafana>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Create users: `homelab-viewer` and `homelab-test`
