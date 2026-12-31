# PruneMate

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/prunemate.png)

The configuration schedules cleanup every Sunday at 06:00 _Europe/Bratislava_ time.
It prunes unused images, stopped containers, unused networks, and build cache older than 24 hours.
Volume pruning is disabled.
The `prunemate.keep` label protects matching containers, images, and networks from cleanup

The container uses _UTC_, while PruneMate uses _Europe/Bratislava_ for its schedule and application timestamps

The local Docker connection uses stunnel because PruneMate supports mTLS for additional hosts but not its built-in local host.
SockGuard restricts the Docker API to inventory and prune endpoints.

The stats endpoints require the configured API key in the `X-API-Key` header or an authenticated session

The image contains a read-only `config.json`.
Change the repository file and rebuild the image to update settings.
An existing `config.json` in the data directory is no longer used and is not deleted.
Statistics, run history, and scheduler state remain in the writable data directory

PruneMate reports that the configuration directory is not writable.
Its warning also mentions statistics and history, but those are configured separately in the writable data directory

## Docs

- GitHub: <https://github.com/anoniemerd/PruneMate>
- Installation: <https://prunemate.org/installation.html>

## Before initial installation

- Follow the general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)
- Generate user password hash using the command below and store it with the matching password in the secrets file

```sh
docker run --interactive --tty --rm --env "PASSWORD=$(pbpaste)" anoniemerd/prunemate:latest sh -c 'exec python /app/prunemate.py --gen-hash "$PASSWORD"' | pbcopy
```

## After initial installation

- N/A
