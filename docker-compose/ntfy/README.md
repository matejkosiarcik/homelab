# Ntfy

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/ntfy.png)

ntfy accepts notifications over HTTP and through its SMTP listener on port 25 in production.
The iOS client must use the same server URL as `NTFY_BASE_URL`.

The application keeps its message cache and data in separate directories under `app-data/app`.
The setup service runs administrative commands through SockGuard and the Docker socket proxy.

The entrypoint checks the syntax of the YAML configuration before starting ntfy.

## Docs

- Docs: <https://docs.ntfy.sh>
    - Install guide: <https://docs.ntfy.sh/install>
    - <!-- textlint-disable -->
      Install guide - Docker: <https://docs.ntfy.sh/install/#docker>
      <!-- textlint-enable -->
- GitHub: <https://github.com/binwiederhier/ntfy>
- DockerHub: <https://hub.docker.com/r/binwiederhier/ntfy>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Configure basic settings
- Read publisher token and save it in Vaultwarden:
    - `docker exec -it ntfy-app /bin/sh -c 'ntfy token list homelab-publisher'`

## Publishing notifications

For publishing notifications to ntfy (see also: <https://github.com/caronc/apprise/wiki/Notify_ntfy>):

```txt
ntfys://<token>@ntfy.matejhome.com/<topic>
```

Alternatively you can also publish via email (see also <https://github.com/caronc/apprise/wiki/Notify_email>):

```txt
mailto://ntfy-<topic>+<token>@ntfy.matejhome.com
```

Obviously replace `<token>` and `<topic>` with their respective values (remove enclosing `<>`).
