# SpeedTest Tracker

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/speedtesttracker.png)

Speedtest Tracker runs an internet speed test at 15 minutes past each hour in production.
Development runs a test every ten minutes.
Before starting the app, the entrypoint waits up to 90 seconds for an authenticated PostgreSQL connection
to `postgres:5432` on the internal network.
It uses the `postgres` user and the `database` database with password authentication and mutual TLS.
The app verifies the server certificate and hostname.
PostgreSQL persists its data in `app-data/postgres/data`.

The container uses a read-only root filesystem.
Laravel's cache, session, and compiled-view directories and the Ookla CLI home directory
use writable tmpfs mounts.
Application storage persists at `app-data/app/storage` and configuration at `app-data/app/data`.
The s6 runtime uses the root-owned `/run` tmpfs mount.

The public dashboard is disabled.
Nginx connects to the application over HTTPS on port 443.

## Docs

Speedtest Tracker (official):

- Homepage: <https://speedtest-tracker.dev>
- Docs: <https://docs.speedtest-tracker.dev>
- GitHub: <https://github.com/alexjustesen/speedtest-tracker>

LinuxServer (unofficial):

- LinuxServer docs: <https://docs.linuxserver.io/images/docker-speedtest-tracker>
- LinuxServer GitHub: <https://github.com/linuxserver/docker-speedtest-tracker>
- LinuxServer DockerHub: <https://hub.docker.com/r/linuxserver/speedtest-tracker>

## Secrets

Generate the following values and store them under `speedtesttracker` in SOPS.

- `app.app_key`: `printf 'base64:' && openssl rand -base64 32`

## Before initial installation

- To retain existing SQLite data, back up `app-data/app/data/database.sqlite` and migrate it separately.
  A fresh PostgreSQL database does not import users, API tokens, settings or results from SQLite.
- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup speed thresholds
- Add (always) webhook to healthchecks
    - `https://healthchecks.matejhome.com/ping/<ping-key>/speedtesttracker-app`
- Create an API token with the `speedtests:run` permission for the initial speed test
  and a read-only token for consumers.
  Store them in `speedtesttracker.app.api_key_writeonly` and `speedtesttracker.app.api_key_readonly` in SOPS.
  Save the read-only token in Vaultwarden.
  Regenerate the secrets and recreate both the app and PostgreSQL containers together.
  The helper generates new certificates on each run, so both containers need the matching set.
  Setup retries until it can queue the initial speed test with the write token.
