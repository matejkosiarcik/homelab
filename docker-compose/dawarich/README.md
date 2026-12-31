# Dawarich

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/dawarich.png)

Dawarich stores location history in PostGIS and uses Redis for the Sidekiq job queue.
The web application and worker share the public files, storage and watched import directory.
Place files for automatic import in `app-data/app/watched`.

Nginx sends application requests to port 3000.
Prometheus collects application metrics at `/metrics` and Redis metrics at `/redis/metrics`.

## Docs

- Docs: <https://dawarich.app/docs/intro>
    - Telemetry: <https://dawarich.app/docs/tutorials/telemetry>
    - Prometheus exporter: <https://dawarich.app/docs/tutorials/monitoring-with-prometheus>
- GitHub: <https://github.com/Freika/dawarich>
- DockerHub: <https://hub.docker.com/r/freikin/dawarich>

## Secrets

Generate the following values and store them in SOPS:

- `app.secret_key_base`
- `decryptor.secret_key`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Change credentials - defaults: `demo@dawarich.app:safepassword` -> `matej@matejhome.com:<password>`
- Add user `homelab-test` (`homelab-test@matejhome.com`)
- Save _API key_ in Vaultwarden
