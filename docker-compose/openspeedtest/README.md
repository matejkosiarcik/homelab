# OpenSpeedTest

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/openspeedtest.png)

OpenSpeedTest measures throughput between the browser and this server.
Nginx terminates HTTPS and forwards test traffic over HTTP to port 3000 to reduce processing overhead.

The stack has no persistent test result database.

## Docs

- Docs: <https://openspeedtest.com> <!-- Website down --> <!-- markdown-link-check-disable-line -->
    - Installation guide: <https://openspeedtest.com/selfhosted-speedtest> <!-- Website down --> <!-- markdown-link-check-disable-line -->
- GitHub: <https://github.com/openspeedtest/Speed-Test> and <https://github.com/openspeedtest/Docker-Image>
- DockerHub: <https://hub.docker.com/r/openspeedtest/latest>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
