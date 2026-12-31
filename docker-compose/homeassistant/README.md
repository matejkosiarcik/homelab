# Home Assistant

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/homeassistant.png)

Home Assistant runs the home automation dashboard and device integrations.
The setup service prepares the application configuration.
The instance mounts `app-data/app/data` at `/config` to preserve settings and device registrations.

Nginx forwards dashboard and API requests to port 8123.
The dashboard refers to devices by the entity IDs listed below.

The entrypoint checks the syntax of the managed YAML configuration, dashboards and scripts before linking them.

## Docs

- Generic installation tutorial: <https://www.home-assistant.io/installation>
- Container installation tutorial: <https://www.home-assistant.io/installation/linux#install-home-assistant-container>
- Configuration guide: <https://www.home-assistant.io/docs/configuration>
- Official DockerHub: <https://hub.docker.com/r/homeassistant/home-assistant>

---

\(Note: LinuxServer unused\)

- LinuxServer docs: <https://docs.linuxserver.io/images/docker-homeassistant>
- LinuxServer GitHub: <https://github.com/linuxserver/docker-homeassistant>
- LinuxServer DockerHub: <https://hub.docker.com/r/linuxserver/homeassistant>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Finish the remaining onboarding steps
- Create access tokens for `homelab-viewer` and `homelab-admin` required by other apps
- Connect smart devices.
  Use these exact names and identifiers from the list of devices below.

Devices:

| Device          | Integration Type  | Name                 | ID                   | Network domain                   |
|-----------------|-------------------|----------------------|----------------------|----------------------------------|
| TV (TCL 40V5C)  | Android TV Remote | `Living Room TV`     | `living_room_tv`     | `livingroom-tv.matejhome.com`    |
| TV Box (Xiaomi) | Android TV Remote | `Living Room TV Box` | `living_room_tv_box` | `livingroom-tvbox.matejhome.com` |

The TCL TV dashboard mirrors the Xiaomi TV Box controls and assumes the TV supports the
[Android TV Remote integration](https://www.home-assistant.io/integrations/androidtv_remote/).
Pair the TV using its network domain and the on-screen pairing code.
Name the remote entity `remote.living_room_tv`.
The dashboard also expects `media_player.living_room_tv` from a compatible media player integration.
Set its entity ID in Home Assistant if necessary.
Available commands and power-on behavior depend on the TV model, firmware, and active app.
