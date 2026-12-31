# PruneMate

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/prunemate.png)

PruneMate runs every Sunday at 06:00 in the _Europe/Bratislava_ time zone.
It prunes unused images, stopped containers, unused networks and build cache older than 24 hours.
Volume pruning is disabled.
The `prunemate.keep` label protects matching containers, images and networks from cleanup.

PruneMate sends a start ping to Healthchecks when scheduled pruning begins and reports the run status on completion.
An unreachable host or a failed prune operation marks the run as failed, including failures on the local Docker mock.
PruneMate continues with the remaining operations after an individual operation fails.
Manual runs and skipped jobs send no pings.
The secrets helper supplies `HOMELAB_HEALTHCHECK_URL` in `app.env`.
An empty URL disables pings.

The container uses UTC.
PruneMate uses _Europe/Bratislava_ for its schedule and application timestamps.

PruneMate connects to the four [PruneMate agents](../prunemate-agent/README.md) using mutual TLS.
The remote host certificates are mounted under `/homelab/prunemate-certs`.
For the built-in local host, PruneMate connects to the shared [Docker mock](../../docker-images/docker-mock/) service on the internal network.
The mock reports an empty local host for Docker inventory and returns successful no-op prune results.
It covers Docker Engine API v1.47 and the newer image attestation endpoint as a stateless empty daemon.
Resource lookups return 404, while creation and other mutation requests return no-op responses without storing state.
Streaming requests and protocol upgrades return HTTP 501 without establishing a stream.
The stats endpoints require an API key in the `X-API-Key` header or an authenticated session.

The image contains a read-only [config.json](../../docker-images/prunemate/app/config.json).
The entrypoint checks that it is readable and contains valid JSON.
Edit that file and rebuild the image to change settings.
The startup warning about the read-only configuration directory is expected.
PruneMate stores statistics, run history and scheduler state separately in the writable `app-data/app/data` directory.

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
