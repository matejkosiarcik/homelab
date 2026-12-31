# Smtp4Dev

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/smtp4dev.png)

smtp4dev captures outgoing mail from applications for inspection.
The production stack accepts SMTP on TCP port 25.
Nginx forwards the mailbox interface to port 5000.

Captured messages persist in `app-data/app/data`.

## Docs

- Docs: <https://mailosaur.com/blog/a-guide-to-smtp4dev>
    - Installation <https://github.com/rnwood/smtp4dev/wiki/Installation>
    - Configuration: <https://github.com/rnwood/smtp4dev/wiki/Configuration>
- GitHub: <https://github.com/rnwood/smtp4dev>
- DockerHub: <https://hub.docker.com/r/rnwood/smtp4dev>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
