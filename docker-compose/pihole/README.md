# Pi-hole

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/pihole.png)

Pi-hole filters DNS requests on TCP and UDP port 53 in production.
Development binds both protocols to port 8053 on the loopback interface.
Nginx serves the administration interface at `/admin`.

The setup service runs the Pi-hole CLI through SockGuard and the Docker socket proxy.
Prometheus collects Pi-hole metrics at `/metrics` and SockGuard metrics at `/docker-sockguard/metrics`.

The entrypoint checks the syntax of an existing Pi-hole TOML configuration before startup.

## Docs

PiHole:

- Docs: <https://docs.pi-hole.net>
    - <!-- textlint-disable -->
      Docker: <https://docs.pi-hole.net/docker>
      <!-- textlint-enable -->
    - FTL Configuration: <https://docs.pi-hole.net/ftldns/configfile>
- GitHub: <https://github.com/pi-hole/docker-pi-hole>
- DockerHub: <https://hub.docker.com/r/pihole/pihole>

Prometheus exporter:

- GitHub: <https://github.com/eko/pihole-exporter>
- DockerHub: <https://hub.docker.com/r/ekofr/pihole-exporter>

Other notes:

- If proxy will cause issues, see:
  <https://www.reddit.com/r/pihole/comments/tttp7j/pihole_with_nginx_reverse_proxy_redirection_to>
- The setup script is inspired by:
  <https://www.devwithimagination.com/2021/01/05/how-i-configure-pi-hole-without-the-ui>

## Domain list

Run `sh docker-images/pihole/app/domains/build.sh` after changing deployed application domains or IP addresses, and commit the updated `app-domains.txt` before building the image.

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Optional: Configure API password
    - Disable destructive API actions
