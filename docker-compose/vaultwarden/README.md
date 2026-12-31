# Vaultwarden

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/vaultwarden.png)

Vaultwarden serves the web vault and client API at the configured instance URL.
Public signups are disabled.
The server sends email through smtp4dev on port 25.

Vault data persists in `app-data/app/data`.
Nginx forwards web and API requests to the application on port 80.

## Docs

- Install tutorial: <https://community.hetzner.com/tutorials/how-to-set-up-vaultwarden> <!-- Frequent network errors --> <!-- markdown-link-check-disable-line -->
- GitHub: <https://github.com/dani-garcia/vaultwarden>
- DockerHub: <https://hub.docker.com/r/vaultwarden/server>

Bitwarden:

- Docs: <https://bitwarden.com/help>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Create accounts `matej`, `homelab-viewer` and `homelab-test` on `https://vaultwarden.tld/admin`
- Create `Homelab` organization from `matej` user
- Import passwords from JSON/CSV backup
    - Change imported collection from `Default collection` to `Homelab`
- Share `Homelab` organization+collection with `homelab-viewer` (readonly)
- Login personal PC and all servers
