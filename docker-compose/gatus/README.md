# Gatus

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/gatus.png)

Gatus builds its monitoring configuration from application and server settings plus the extra checks in
`docker-images/gatus/app/extra-entries.yml`.
Gatus records check results in SQLite under `app-data/app/data`.
Production delays startup by ten seconds.

Gotify delivers alerts using the token supplied in the application environment.

The entrypoint checks the syntax of the generated YAML configuration before starting Gatus.

## Docs

- <!-- textlint-disable -->
  GitHub: <https://github.com/TwiN/gatus?tab=readme-ov-file#docker>
  <!-- textlint-enable -->
- DockerHub: <https://hub.docker.com/r/twinproduction/gatus>

## Network monitoring

Network equipment ICMP checks use the custom domains in
[Pi-hole's extra domains](../../docker-images/pihole/app/domains/extra-domains.txt).
Keep [Gatus's network entries](../../docker-images/gatus/app/extra-entries.yml) aligned when these domains change.

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
