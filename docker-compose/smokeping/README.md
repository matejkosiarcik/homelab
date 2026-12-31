# SmokePing

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/smokeping.png)

SmokePing measures network latency and packet loss.
The backend writes measurements to `app-data/app/data`.
The frontend mounts the same directory read-only to render graphs.

Nginx forwards browser requests to the frontend on port 8080.

## Docs

- Docs: <https://oss.oetiker.ch/smokeping/doc>
    - Documentation: <https://oss.oetiker.ch/smokeping/doc/index.en.html>
    - FPing probe: <https://oss.oetiker.ch/smokeping/probe/FPing.en.html>
- GitHub: <https://github.com/oetiker/SmokePing>

## Before initial installation

- Follow the general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- N/A
