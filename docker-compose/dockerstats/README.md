# Docker stats

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/dockerstats.png)

Docker Stats Exporter collects container resource usage from the local Docker API.
The exporter connects through stunnel, SockGuard and the Docker socket proxy.
The proxy allows container queries and the exporter has no host socket mount.

Nginx serves exporter metrics at `/metrics` and SockGuard metrics at `/docker-sockguard/metrics`.
The file server handles the root page.

## Docs

- GitHub: <https://github.com/wywywywy/docker_stats_exporter>
- DockerHub: <https://hub.docker.com/r/wywywywy/docker_stats_exporter>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
