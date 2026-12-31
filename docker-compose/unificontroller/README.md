# UniFi Controller

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/unificontroller.png)

The UniFi Network application connects to a dedicated MongoDB service.
The stack stores controller configuration in `app-data/app/data` and database files in `app-data/mongodb/data`.

Nginx connects to the controller over HTTPS on port 8443.
Production also publishes device communication ports directly, including TCP 8080 for inform requests
and UDP 10001 for discovery.

## Docs

UniFi (official):

- Docs:
    - Open ports guide: <https://help.ui.com/hc/en-us/articles/218506997-UniFi-Network-Required-Ports-Reference>

LinuxServer (unofficial):

- LinuxServer docs: <https://docs.linuxserver.io/images/docker-unifi-network-application>
- LinuxServer GitHub: <https://github.com/linuxserver/docker-unifi-network-application>
- LinuxServer DockerHub: <https://hub.docker.com/r/linuxserver/unifi-network-application>

The MongoDB image uses the official MongoDB image with mTLS plus password auth.

## Secrets

Generate the following values and store them in SOPS:

Generate a PKCS#12 keystore for the instance's `app.keystore`.
Set the domain and IP to the addresses used by the development instance:

```sh
unifi_domain=localhost
unifi_ip=127.0.0.1
openssl genrsa -out ca.key 4096
openssl req -x509 -new -nodes -key './ca.key' -sha256 -days 3651 -subj '/C=SK/ST=SK/L=Bratislava/O=Homelab/OU=Homelab/CN=Homelab' -out './ca.crt'
openssl req -new -newkey rsa:2048 -nodes -sha256 -subj "/CN=${unifi_domain}/OU=Homelab/O=Homelab/L=Bratislava/ST=SK/C=SK" -keyout './server.key' -out './server.csr'
printf '%s\n' "subjectAltName = DNS:${unifi_domain}, DNS:unifi, IP:${unifi_ip}" >'./extfile.cnf'
openssl x509 -req -in './server.csr' -CA './ca.crt' -CAkey './ca.key' -CAcreateserial -out './server.crt' -days 3650 -sha256 -extfile './extfile.cnf'
openssl pkcs12 -export -name unifi -in './server.crt' -inkey './server.key' -certfile './ca.crt' -out keystore -passout 'pass:aircontrolenterprise'
# base64 <'./keystore' | tr -d '\n' | pbcopy
```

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
