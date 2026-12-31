# NPM Cache

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/npmcache.png)

NPM Cache proxies npm registry requests through the application on port 8080.
The proxy uses Redis for caching and connects with a client certificate over TLS.

Nginx routes `/redis/metrics` to the Redis exporter and registry requests to the proxy.

## Docs

- GitHub: <https://github.com/stackdumper/npm-cache-proxy>
- DockerHub: <https://hub.docker.com/r/pkgems/npm-cache-proxy>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
