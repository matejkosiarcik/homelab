# Vikunja

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/vikunja.png)

Vikunja serves the task interface and API on port 3456 behind Nginx.
Public registration is disabled in production and enabled in development.

The database and uploaded files have separate mounts.
Back up both `app-data/app/db` and `app-data/app/files` to preserve tasks and their attachments.

The entrypoint checks the syntax of the YAML configuration before starting Vikunja.

## Docs

- Docs: <https://vikunja.io/docs>
    - Install guide: <https://vikunja.io/docs/installing>
    - Configuration: <https://vikunja.io/docs/config-options>
- GitHub: <https://github.com/go-vikunja/vikunja>
- DockerHub: <https://hub.docker.com/r/vikunja/vikunja>

## Secrets

Generate the following values and store them in SOPS:

- `app.secret_key`: `openssl rand -hex 32`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Create new users: `matej`, and `homelab-test` with commands:
    - `MATEJ_PASSWORD="$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' vikunja-app | sed -n 's~^MATEJ_PASSWORD=~~p')"`
      `docker exec -it vikunja-app '/app/vikunja/vikunja' user create --email 'matej@matejhome.com' --username 'matej' --password "${MATEJ_PASSWORD}"`
      `unset MATEJ_PASSWORD`
    - `HOMELAB_TEST_PASSWORD="$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' vikunja-app | sed -n 's~HOMELAB_TEST_PASSWORD=~~p')"`
      `docker exec -it vikunja-app '/app/vikunja/vikunja' user create --email 'homelab-test@matejhome.com' --username 'homelab-test' --password "${HOMELAB_TEST_PASSWORD}"`
      `unset HOMELAB_TEST_PASSWORD`
    - Confirm both email addresses
- Create API key (readonly)
