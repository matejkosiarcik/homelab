# Unbound blackhole

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/unbound-blackhole.png)

Unbound applies the `always_null` policy to the root DNS zone.
IPv4 lookups return `0.0.0.0` and IPv6 lookups return `::`.
The [internal resolver](../unbound/README.md) uses this service for names outside its local zones.

Production publishes TCP and UDP port 53.
Nginx exposes resolver metrics through the Prometheus exporter at `/metrics`.

## Docs

- Unbound GitHub: <https://github.com/NLnetLabs/unbound>
- Prometheus exporter GitHub: <https://github.com/letsencrypt/unbound_exporter>
