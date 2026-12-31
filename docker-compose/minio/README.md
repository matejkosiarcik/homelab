# MinIO

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/minio.png)

MinIO serves the S3 API and browser console on the same HTTPS host.
Nginx forwards `/ui/` to the console on port 9001 and the root route to the S3 API on port 9000.
Use the root URL as the endpoint for S3 clients.

The setup service initializes MinIO and object data persists in `app-data/app/data`.
Prometheus collects cluster metrics from `/minio/v2/metrics/cluster`.

## Docs

Server:

- Docs: <https://min.io/docs>
    - Install guide:
      <https://min.io/docs/minio/linux/operations/install-deploy-manage/deploy-minio-single-node-single-drive.html>
    - Container guide: <https://min.io/docs/minio/container/index.html>
    - Reverse proxy guide: <https://min.io/docs/minio/linux/integrations/setup-nginx-proxy-with-minio.html>
    - Monitoring with prometheus:
      <https://min.io/docs/minio/linux/operations/monitoring/collect-minio-metrics-using-prometheus.html>
- DockerHub: <https://hub.docker.com/r/coollabsio/minio>

Client:

- Docs: <https://min.io/docs/minio/linux/reference/minio-mc.html>
- GitHub: <https://github.com/minio/mc>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Create prometheus token with local CLI
    - `mc alias set homelab 'https://minio.matejhome.com'`
    - `mc admin prometheus generate homelab`
