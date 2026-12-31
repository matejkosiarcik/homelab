# Docker apps

This directory contains base configuration for individual Docker applications.
Each application's readme describes its configured behavior and includes its architecture diagram.

In each app's `config.yml`, `nginx.routes` defines the active proxy routes.
The `apache.routes` entries retain the corresponding Apache configuration for compatibility.
See the [template config](.template/config.yml) for examples.
