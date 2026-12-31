# LibreTranslate

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/libretranslate.png)

LibreTranslate loads translation models during the image build.
The web interface and translation API share the Nginx route to port 5000.

The application uses temporary filesystems for its configuration directory and `/homelab/db`.
Recreating the container clears both directories.

## Docs

- Homepage: <https://libretranslate.com>
- Docs: <https://docs.libretranslate.com>
    - Install guide: <https://docs.libretranslate.com/guides/installation>
- GitHub: <https://github.com/LibreTranslate/LibreTranslate>
- DockerHub: <https://hub.docker.com/r/libretranslate/libretranslate>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
