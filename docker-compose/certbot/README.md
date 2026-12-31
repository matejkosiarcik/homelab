# Certbot

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/certbot.png)

Certbot runs daily at 00:30 in the _Europe/Bratislava_ time zone.
It uses the Websupport DNS API for domain validation and keeps Let's Encrypt state in `app-data/certs/letsencrypt`.

The file server serves the contents of `app-data/app/data` under `/download/`.
This lets certificate consumers retrieve the exported files independently of the renewal job.

## Docs

Websupport:

- API Docs: <https://rest.websupport.sk/v2/docs/intro>
- API Swagger: <https://rest.websupport.sk/v2/docs>
- API keys: <https://www.websupport.sk/podpora/kb/api-keys>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
