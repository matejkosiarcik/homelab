# Git Cache

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/gitcache.png)

Git Cache forwards Git requests to the repository host configured in `UPSTREAM_URL`.
Nginx forwards client requests to the cache on port 8080.
The application connects to PostgreSQL and Redis using separate client certificates.

Prometheus collects Redis metrics through `/redis/metrics`.

## Docs

- [Application source](../../docker-images/gitcache/app/)

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
