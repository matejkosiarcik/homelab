# Crossroad

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/crossroad.png)

Crossroad provides a directory of links to homelab services.
The image builds the dashboard from the application list and service templates in `docker-images/crossroad/app/config`.
Rebuild the image to publish changes to the directory.

The allowed hosts include the configured public address and the internal service address `app:3000`.

The entrypoint checks the syntax of the managed YAML configuration before starting the application.

## Docs

For general homepage docs go to [homepage](../homepage/README.md).

When adding or changing a Crossroad type, update the list of selected types in `docker-images/crossroad/app/config/app/build.sh`.
After changing server or application configuration, regenerate the app list before building the image:

```sh
sh './docker-images/crossroad/app/config/app/build.sh'
```

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
