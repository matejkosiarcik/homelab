# SpeedTest Tracker

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/speedtesttracker.png)

Speedtest Tracker runs an internet speed test at 15 minutes past each hour in production.
Development runs a test every five minutes.
Results persist in the SQLite database at `app-data/app/data/database.sqlite`.

The container uses a read-only root filesystem.
Laravel's cache, session, and compiled-view directories and the Ookla CLI home directory
use writable tmpfs mounts.
Application storage persists at `app-data/app/storage`, and configuration and the SQLite database
remain in `app-data/app/data`.
`DB_DATABASE` points directly to the mounted SQLite file so initialization does not modify its
image-owned symlink.
The s6 runtime uses the existing executable, root-owned `/run` tmpfs mount.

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

Generate the following values and store them in SOPS:

- `app.app_key`: `printf 'base64:' && openssl rand -base64 32`

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup speed thresholds
- Add (always) webhook to healthchecks
    - `https://healthchecks.matejhome.com/ping/<ping-key>/speedtesttracker-app`
- Add readonly API token for other services and save it in Vaultwarden
