# NodeExporter

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/nodeexporter.png)

Node Exporter publishes host resource metrics for Prometheus at `/metrics`.
In production, the exporter mounts the host root filesystem read-only at `/host` with `rslave` propagation
so it can see new host mounts.

Nginx forwards requests to the exporter on port 9100.
The separate file server supplies the favicon.

## Docs

- GitHub: <https://github.com/prometheus/node_exporter>
- DockerHub: <https://hub.docker.com/r/prom/node-exporter>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
