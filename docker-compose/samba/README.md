# SMB

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/samba.png)

Samba serves the directory mounted at `/data` over SMB on TCP ports 139 and 445 in production.
The production share uses the host path in `DOCKER_COMPOSE_SAMBA_PATH`.
Development uses `app-data/app/data`.

Nginx forwards `/metrics` to the exporter on port 9922 and serves the root page from the file server.

## Docs

- Samba setup tutorial: <https://wiki.samba.org/index.php/Setting_up_Samba_as_a_Standalone_Server> <!-- Error 500 --> <!-- markdown-link-check-disable-line -->
- `smb.conf` manpage: <https://www.samba.org/samba/docs/current/man-html/smb.conf.5.html> <!-- Unavailable server --> <!-- markdown-link-check-disable-line -->

Prometheus exporter:

- GitHub: <https://github.com/imker25/samba_exporter/tree/main>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
