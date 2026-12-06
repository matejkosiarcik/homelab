# Matej's personal homelab

This is my personal homelab config.
Given the nature of this project, as it applies only to me, third-party pull requests are not expected.

General structure for this repository:

- `/ansible/` - Ansible playbooks for easy maintenance for multiple servers
- `/docs/` - General documentation and installation guides
- `/docker-images/` - Contains Dockerfiles for all individual Docker images
- `/docker-compose/` - Reusable config for entire individual docker-apps. Each compose stack references one or more
  Dockerfiles from `docker-images`
- `/other-apps/` - Non-Docker apps (eg. for microcontrollers)
- `/sites/` - Configuration for each site
    - `/sites/<site>/servers/<server>` - Files related to a single server
        - `/sites/<site>/servers/<server>/docker-apps` - Docker apps that run on this server. Each app references
          exactly one `docker-compose` stack

## Pretty images

What does your homelab do? TL;DR:

Apps:
![diagram](./docs/diagrams/out/homelab-apps.png)

Network:
![diagram](./docs/diagrams/out/apartment-network.png)

## Docker guidelines

Each app container image should abide by the following rules:

- Minimal filesystem:
    - Ideal container image has only 1 file - the app itself. Realistically other files are required, eg. `entrypoint`
      and `healthcheck` executables, config files, runtime interpreter, etc...
    - Based on scratch or distroless image. This is partially for security and also to easily being able to reason and
      audit about the image contents.
    - If possible omit shell altogether and compile the app and any support scripts.
    - Each executable inside should be statically compiled. This eliminates unnecessarily files in `/lib`.
    - Each executable inside should be compiled with optimizations enabled in its compilation stage.
- Check runtime dependencies:
    - Before starting the app check runtime dependencies (eg. database) is available first.
- No root:
    - Do not run as root. Each container should run as dedicated `homelab` user instead. The UID should match the server
      where the container runs.
    - Have minimal users - other then `homelab` and `root`, there should be no other users, unless the container really
      needs them.
- No unnecessary writes:
    - The app should run with `readonly` filesystem in the container and only write into dedicated data, log, or tmpfs
      mount-points.
- Least privileges:
    - Apps should run with security_opt `no-new-privileges:true` and cap_drop `ALL`.
- Reverse proxy:
    - Only `apache` should bind to ports `80,443`, and proxy requests to the app. This allows flexibility in
      conditionally proxying requests to different upstream containers given the request path, eg. proxy `/*` to app,
      but proxy `/metrics` into a dedicated prometheus-exporter container if the app does not have built-in support.
- Secure communication:
    - Enable and force HTTPS for inbound and outbound connections, and inside each app compose stack.
    - Use mTLS for TCP connections, even inside the compose stack.
