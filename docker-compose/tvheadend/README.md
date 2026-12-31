# Tvheadend

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/tvheadend.png)

Tvheadend uses the host's DVB devices at `/dev/dvb` in production.
It stores configuration in `app-data/app/data` and recordings in `app-data/app/recordings`.

Nginx forwards web requests to port 9981.
Production also publishes TCP port 9982 directly for HTSP clients.

## Docs

Tvheadend (official):

- Docs: <https://docs.tvheadend.org/documentation>
- GitHub: <https://github.com/tvheadend/tvheadend>

LinuxServer (unofficial):

- LinuxServer docs: <https://docs.linuxserver.io/images/docker-tvheadend>
- LinuxServer GitHub: <https://github.com/linuxserver/docker-tvheadend>
- LinuxServer DockerHub: <https://hub.docker.com/r/linuxserver/tvheadend>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup users `matej` (admin), `homelab-stream`, `homelab-test`
- Setup anonymous user, in order to allow jellyfin to load channel logos, accordingly:
    - ![anonymous user](./anonymous%20user.png)
- Setup channels
