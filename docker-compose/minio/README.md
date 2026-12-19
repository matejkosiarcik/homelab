# MinIO

![diagram](../../docs/diagrams/out/apps/minio.png)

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
- If you override `MINIO_URL` for client setup, use a hostname or IP allowed by the
  [shared healthcheck](../../docker-images/.shared/healthcheck/README.md)

## After initial installation

- Create prometheus token with local CLI
    - `mc alias set homelab 'https://minio.matejhome.com'`
    - `mc admin prometheus generate homelab`
