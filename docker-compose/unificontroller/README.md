# UniFi Controller

![diagram](../../docs/diagrams/out/apps/unificontroller.png)

## Docs

UniFi (official):

- Docs:
    - Open ports guide: <https://help.ui.com/hc/en-us/articles/218506997-UniFi-Network-Required-Ports-Reference>

LinuxServer (unofficial):

- LinuxServer docs: <https://docs.linuxserver.io/images/docker-unifi-network-application>
- LinuxServer GitHub: <https://github.com/linuxserver/docker-unifi-network-application>
- LinuxServer DockerHub: <https://hub.docker.com/r/linuxserver/unifi-network-application>

The MongoDB image uses the official MongoDB image with mTLS plus password auth.

## Note for Healtcheck

This is good `/status`:

```json
{
  "meta": {
    "rc": "ok",
    "up": true,
    "server_version": "[REDACTED]",
    "uuid": "[REDACTED]"
  },
  "data": []
}
```

This is bad (still starting) `/status`:

```json
{
  "meta": {
    "rc": "ok",
    "server_version": "[REDACTED]",
    "server_running": false,
    "db_migrating": false,
    "up": false,
    "app_context_status": "[REDACTED]",
    "app_context_message": "[REDACTED]"
  },
  "data": []
}
```

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Setup main admin account `matej`
- Complete initial wizard / restore from backup
- Setup extra accounts: `homelab-admin`, `homelab-test`, and `homelab-viewer`
- Configure basic settings
    - Setup SMTP server address for emails
- Connect and configure UniFi networks/WiFis/devices
