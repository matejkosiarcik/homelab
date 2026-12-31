# Unbound

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/unbound.png)

The default, personal, guest and IoT resolvers forward all DNS queries to Pi-hole.
Production listens on TCP and UDP port 53.
Development binds both protocols to port 8053 on the loopback interface.

![Internal DNS architecture diagram](../../docs/diagrams/out/apps/unbound-internal.png)

The internal resolver forwards queries for `matejhome.com`, `lan`, `local` and `unifi` to Pi-hole.
It sends all other queries to [Unbound blackhole](../unbound-blackhole/README.md).
The Prometheus exporter serves resolver metrics through `/metrics`.

## Docs

Unbound:

- Docs: <https://unbound.docs.nlnetlabs.nl>
- GitHub: <https://github.com/NLnetLabs/unbound>

Prometheus exporter:

- GitHub: <https://github.com/letsencrypt/unbound_exporter>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
