# Redis Prometheus exporter

This image runs [redis_exporter](https://github.com/oliver006/redis_exporter) on the internal network.
Apache exposes it at `/redis/metrics` guarded with basic-auth.
The exporter connects to redis via a dedicated `prometheus` account with only readonly access for the default metrics.
