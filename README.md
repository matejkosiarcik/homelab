# Matej's personal homelab

This is my personal homelab config.
Given the nature of this project, as it applies only to me, third-party pull requests are not expected.

General structure for this repository:

- `/ansible/` - Ansible playbooks for easy maintenance for multiple servers
- `/docs/` - General documentation and installation guides
- `/docker-images/` - Contains Dockerfiles for all individual Docker images
- `/docker-compose/` - Reusable config for entire individual docker-apps. Each compose stack references one or more Dockerfiles from `docker-images`
- `/other-apps/` - Non-Docker apps (eg. for microcontrollers)
- `/sites/` - Configuration for each site
    - `/sites/<site>/servers/<server>` - Files related to a single server
        - `/sites/<site>/servers/<server>/docker-apps` - Docker apps that run on this server. Each app references exactly one `docker-compose` stack

What does your homelab do? TL;DR:

Apps:
![diagram](./docs/diagrams/out/homelab-apps.png)

Network:
![diagram](./docs/diagrams/out/apartment-network.png)

Manifesto:

Each app container image should abide by the following rules:

- Be minimal:
    - Ideal container image has only 1 file - the app itself. Realistically other files are required, eg. `healthcheck` executable, config files, runtime interpreter, etc...
    - Based on scratch or distroless image. This is partially for security and also to easily being able to reason about the image contents.
    - If possible omit shell altogether and compile the app and any support scripts.
    - Each executable inside should be statically compiled. This eliminates unnecessarily files in `/lib`.
    - Each executable inside should be compiled with optimizations enabled in its compilation stage.
- Be convenient:
    - Check runtime dependencies in it's entrypoint. Do not blindly start the app without checking if database is available first.
- Be safe:
    - Do not run as root. Each container should run as dedicated `homelab` user instead. The UID should match the server where the container runs.
    - Have minimal users - other then `homelab` and `root`, there should be no other users.
