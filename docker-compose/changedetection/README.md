# Changedetection

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/changedetection.png)

ChangeDetection monitors web pages and stores its watches and snapshots in `app-data/app/data`.
For pages that require JavaScript, the application connects to a separate Playwright browser at
`ws://sockpuppetbrowser:3000`.
Nginx forwards the web interface to the application on port 5000.

## Docs

Changedetection:

- Homepage: <https://changedetection.io>
- GitHub: <https://github.com/dgtlmoon/changedetection.io>
- DockerHub: <https://hub.docker.com/r/dgtlmoon/changedetection.io>

SockPuppetBrowser (used for opening \[web\] sites):

- GitHub: <https://github.com/dgtlmoon/sockpuppetbrowser>
- DockerHub: <https://hub.docker.com/r/dgtlmoon/sockpuppetbrowser>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup admin password in `/settings#general`
- Setup notifications (ntfy, mail):
    - ntfy: `ntfys://<token>@ntfy.matejhome.com/changedetection` - see also [Ntfy README.md](../ntfy/README.md)
    - gotify: `gotifys://gotify.matejhome.com/<token>` - see also [Gotify README.md](../gotify/README.md)
    - mail: `mailto://placeholder@matejhome.com?smtp=smtp4dev.matejhome.com&from=changedetection@matejhome.com&to=notifications@matejhome.com`
- Tweak settings:
    - Change `General > Time between checks`
    - Change `General > Jitter`
    - Enable `Fetching > sockpuppetbrowser`
    - Disable `UI Options > Open history in new tab`
    - Enable `Global Filters > Render anchor tag`
    - Create custom groups in `Groups`
- Import watched URLs from backup
