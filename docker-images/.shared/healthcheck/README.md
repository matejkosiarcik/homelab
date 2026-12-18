# Healthcheck

This is a `healthcheck` program for monitoring individual application services, mostly as part of a Docker image.
The `healthcheck` executable accepts one or more `--endpoint` probes.
Run `healthcheck --help` for all supported fields and the network host restrictions.
Use it for startup readiness checks as well as Docker `HEALTHCHECK` instructions.

Some implementation notes:

- There is an intentional restriction in `healthcheck`
  to only allow monitoring local endpoints (localhost, `*.localhost`, internal IPs, `*.matejhome.com`)
  for network probes (HTTP/S, TCP, and database probes).
- When a shell variable is passed in text fields, healthcheck resolves the value.

An example:

```sh
healthcheck --endpoint '{ url: "https://localhost:${HTTPS_PORT}" }'
```

For more examples see `HEALTHCHECK` instructions in Dockerfiles at `/docker-images/**/Dockerfile`.
