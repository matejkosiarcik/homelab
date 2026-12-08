# Wikipedia

![diagram](../../docs/diagrams/out/apps/kiwix.png)

## Docs

Kiwix:

- Homepage: <https://kiwix.org> <!-- Website 503 --> <!-- markdown-link-check-disable-line -->
- GitHub: <https://github.com/kiwix/kiwix-tools>
- GHCR registry: <https://github.com/kiwix/kiwix-tools/pkgs/container/kiwix-serve>
- Kiwix archives:
    - Wikipedia: <https://download.kiwix.org/zim/wikipedia>
    - Wiktionary: <https://download.kiwix.org/zim/wiktionary>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Copy ZIM files:
    - Wikipedia: `scp wikipedia*.zim homelab@server-odroid-h4-ultra.matejhome.com:~/git/homelab/sites/.current/servers/.current/docker-apps/kiwix-wikipedia/app-data/app/data/`
    - Wiktionary: `scp wiktionary*.zim homelab@server-odroid-h4-ultra.matejhome.com:~/git/homelab/sites/.current/servers/.current/docker-apps/kiwix-wiktionary/app-data/app/data/`
