# Koffan

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/koffan.png)

Koffan serves a shared shopping list on port 8080 behind Nginx.
The application reads the shared password from `APP_PASSWORD`.
List data persists in `app-data/app/data`.

## Docs

- Docs: <https://github.com/PanSalut/Koffan/wiki>
- GitHub: <https://github.com/PanSalut/Koffan>
- GHCR registry: <https://github.com/pansalut/Koffan/pkgs/container/koffan>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
