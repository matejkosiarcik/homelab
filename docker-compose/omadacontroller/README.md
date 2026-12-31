# TP-Link Omada SDN Controller

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/omadacontroller.png)

The Omada controller manages TP-Link network devices and keeps its state in `app-data/app/data`.
Nginx connects to the management interface over HTTPS on port 443 in production and 8443 in development.

Production publishes UDP ports 19810, 27001 and 29810 and TCP ports 29811 through 29817
for discovery and device communication.

## Docs

- GitHub: <https://github.com/mbentley/docker-omada-controller>
- DockerHub: <https://hub.docker.com/r/mbentley/omada-controller>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup admin account `matej`
- Setup initial settings + initial login to finish the wizard
- Setup extra accounts: `homelab-admin`, `homelab-test`, and `homelab-viewer`
- Configure basic settings
    - General config and settings customization
    - Setup SMTP server address for emails
    - Send automatic backups via SFTP
    - Send logs to remote syslog server
