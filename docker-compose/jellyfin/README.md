# Jellyfin

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/jellyfin.png)

Jellyfin stores its server configuration and library metadata in `app-data/app/data`, mounted at `/config`.
Nginx forwards web and playback requests to port 8096.

Production exposes UDP port 7359 for client discovery and passes the host's graphics devices under `/dev/dri`
to Jellyfin for hardware acceleration.

The entrypoint checks the syntax of an existing XML configuration before startup.
The setup worker checks the generated XML configuration before enabling metrics.

## Docs

Jellyfin (official):

- Main docs: <https://jellyfin.org/docs/general/quick-start>
    - Install guide: <https://jellyfin.org/docs/general/installation/container>
    - Hardware Acceleration guide: <https://jellyfin.org/docs/general/post-install/transcoding/hardware-acceleration>
      and <https://jellyfin.org/docs/general/post-install/transcoding/hardware-acceleration/intel>
- DockerHub: <https://hub.docker.com/r/jellyfin/jellyfin>
- GHCR: <https://ghcr.io/jellyfin/jellyfin>

LinuxServer (unofficial):

- LinuxServer docs: <https://docs.linuxserver.io/images/docker-jellyfin>
- LinuxServer GitHub: <https://github.com/linuxserver/docker-jellyfin>
- LinuxServer DockerHub: <https://hub.docker.com/r/linuxserver/jellyfin>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Complete initial setup wizard with `matej`
    - Disable remote connections
    - Create `homelab`, `homelab-test`, and `monika` users
- Customize settings (eg. ) (location: Settings -> Administration -> General)
    - Disable "Quick Connect"
    - Verify "Server Name"
    - Create Access token for `Homelab`
    - Change cache path to `/cache`
- Connect to Tvheadend
    - Install Tvheadend plugin (location: Settings -> Administration -> Plugins -> Catalog)
    - Restart Jellyfin (location: Settings -> Dashboard)
    - Configure Tvheadend plugin details (location: Settings -> Administration -> Plugins -> My Plugins -> Tvheadend)
        - Tvheadend address, credentials `stream`
        - Enable "Hide Tvheadend Recordings channel"
    - Refresh Guide Data (location: Settings -> Administration -> Live TV)
- Enable Hardware Acceleration:
    - This requires the host system to support it - additional system packages required, follow Jellyfin HWA docs to
      install them
      <https://jellyfin.org/docs/general/post-install/transcoding/hardware-acceleration/intel/#low-power-encoding>
        - `sudo apt-get install --yes firmware-linux-nonfree intel-gpu-tools vainfo`
    - Then enable Hardware Acceleration in settings accordingly (location: Settings -> Administration -> Playback):
        - Enable HWA via VAAPI
        - Enable all supported codecs for decoding (depends on current machine CPU/GPU)
        - Also enable encoding in HEVC
        - Enable low power encoding
        - Limit encoding threads to 1 (this is enough when HWA is enabled, even for multiple streams, and plays nicely
          with other things running on the host machine)
        - In summary, all the settings from this screenshot (taken on Odroid H3):
          ![Playback settings](./Playback%20settings.png)

NOTE: Some clients may require unchecking "Prefer fMP4-HLS Media Container" for each user/client,
because it is stored on the client-side in browser `localStorage` (location: Settings -> Playback).
