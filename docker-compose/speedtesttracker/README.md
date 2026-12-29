# SpeedTest Tracker

![diagram](../../docs/diagrams/out/apps/speedtesttracker.png)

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
