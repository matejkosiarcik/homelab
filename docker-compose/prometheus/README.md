# Prometheus

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/prometheus.png)

Prometheus collects metrics from the scrape endpoints configured for homelab services.
It keeps 30 days of time series data in `app-data/app/data`.

Nginx forwards the query interface and HTTP API to port 9090.

The entrypoint checks the syntax of the rendered YAML configuration before running the Prometheus validation commands.

## Docs

PiHole:

- Docs: <https://prometheus.io/docs/introduction/overview>
    - Installation: <https://prometheus.io/docs/prometheus/latest/installation>
    - Configuration: <https://prometheus.io/docs/prometheus/latest/configuration/configuration>
- GitHub: <https://github.com/prometheus/prometheus>
- DockerHub: <https://hub.docker.com/r/prom/prometheus>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
