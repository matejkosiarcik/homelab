# SmokePing

![Diagram](../../docs/diagrams/out/apps/smokeping.png)

- [Upstream](https://github.com/oetiker/SmokePing)
- [Documentation](https://oss.oetiker.ch/smokeping/doc/index.en.html)
- [FPing probe](https://oss.oetiker.ch/smokeping/probe/FPing.en.html)

The frontend backports the upstream RRDtool compatibility fix from
[oetiker/SmokePing#494](https://github.com/oetiker/SmokePing/pull/494), because the
latest tagged release otherwise serves error messages instead of graphs with modern RRDtool.

## Image builds

The shared [gitman dependency manifest](../../docker-images/smokeping/gitman.yml)
tracks SmokePing, RRDtool and FPing. Docker build stages clone these repositories,
unshallow them when necessary, and select the latest stable version tag reachable
from each locked revision. Updating the gitman locks makes newer releases eligible;
no application version is hardcoded in the Dockerfiles. The build downloads the
corresponding release archives, including SmokePing from
`https://oss.oetiker.ch/smokeping/pub/`, and installs SmokePing from source.

SmokePing is a Perl application, not a single statically linked executable.
Both final images use `scratch` with the Perl interpreter, its core and required
vendor modules, and only their transitive shared-library dependencies. Build tools,
package managers, Perl POD files, unused Lighttpd modules and extra fonts are omitted.
CA certificates, selected timezone files, users and home directories are assembled
in the standard `homelab_dir` and `prefinal` stages.

- **Backend:** FPing is built as a stripped, static executable without setuid or
  file capabilities. RRDtool's static library, GLib and its dependencies are linked
  into the `RRDs` Perl extension with graph and XML restore support disabled.
  The backend contains no CGI executable, web assets, web server or graphics libraries.
- **Frontend:** RRDtool's static library is linked into `RRDs`, retaining graph
  support and the necessary shared Cairo/Pango/font libraries. XML restore is
  disabled. Only the FastCGI executable and web assets are installed, with one
  DejaVu Sans font. FPing is not installed: upstream skips its executable check in
  CGI mode, so a copied or renamed `true` binary is unnecessary.

The RRDtool Perl bindings are patched to guard their disabled restore/export
functions. The backend also uses explicit Perl call syntax in unused graph code
so it can compile without the graph binding.

Mail, alerts, dynamic-address mail agents and tSmoke reports are not configured.
No mail transport or optional probe dependencies are installed. The `smokemail`
template remains because upstream requires its configuration field even when mail
is unused; it does not enable notifications. The Perl HTTP libraries remain because
SmokePing imports its master/slave modules unconditionally.

## Deployment

Prepared for `home / odroid-h4-ultra` at `10.1.12.81`, with the default domain
`https://smokeping.matejhome.com`. Preparation does not deploy or change the server.

SmokePing runs from source-built images as two non-root containers, each
with its own Dockerfile and entrypoint:
[app-backend](../../docker-images/smokeping/app-backend/) collects ICMP samples and
[app-frontend](../../docker-images/smokeping/app-frontend/) serves FastCGI through
Lighttpd. Both images copy the shared SmokePing
[configuration](../../docker-images/smokeping/config/). The `entrypoint.sh` files are
kept only as readable references for the Go entrypoints.
Apache provides HTTPS and Basic authentication. Only Apache publishes ports 80 and
443; the frontend container has no external network access and mounts the probe
data read-only. At startup, the frontend waits up to 90 seconds for the backend to
create its RRD files.

The backend container pings without `NET_RAW` or a setuid `fping`, using
unprivileged ICMP echo sockets (`socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)`). Linux
allows these only for groups within the per-network-namespace
`net.ipv4.ping_group_range` sysctl. Docker already widens it to all groups
(`0 2147483647`) in each container; Compose narrows it to the container's `homelab`
GID, so only the SmokePing process group may open ping sockets. The backend uses
internal DNS to resolve homelab server hostnames.

Persistent RRD files live in `app-data/app/data`; graph images, FastCGI sockets and
PID files use disposable tmpfs mounts. Healthcheck logs live under
`app-logs/{app-backend,app-frontend}/healthcheck`.

The UI keeps its built-in favicon. The image also extracts that embedded PNG to
`/favicon.png` so the shared Favicons service can serve it at the usual endpoints.

## Secrets

Before provisioning secrets or deploying, add these keys under the `smokeping`
section of [secrets/secrets.enc.yml](../../secrets/secrets.enc.yml) using the normal encrypted-edit workflow:

```yaml
smokeping:
  app:
    matej_user: <password>
    homelab_viewer_user: <password>
    homelab_test_user: <password>
  apache:
    status_user: <password>
    prometheus_user: <password>
```

The existing `healthchecks.app.ping_key`, `certbot.app.certificator_user` and
`certbot.app.homelab_viewer_user` secrets are reused. The Healthchecks check slug is
`smokeping-certificator`. Stored encrypted secret files are not changed by this addition.

Regenerate the application's secrets and those of Gatus and Prometheus after adding
the keys. Regenerate test secrets before running the deployed Playwright tests.
There is no SmokePing-native login or account setup; Apache uses the generated
viewer/admin htpasswd files.

## Targets and sampling

[Targets](../../docker-images/smokeping/config/config.d/Targets) initially monitors the
probe container's loopback interface, the network devices (homelab and ISP routers, Wi-Fi AP and UniFi switches), every homelab
server (`server-<server>.matejhome.com`), Cloudflare (`1.1.1.1`) and Google
(`8.8.8.8`). Edit the build-time configuration and rebuild both
images to change targets. Keep the loopback target for the graph regression test.
The CGI URL is populated from the standard external URL build argument.

[Database](../../docker-images/smokeping/config/config.d/Database) takes 10 samples every
30 seconds. Allow at least two sampling intervals for meaningful latency graphs.
Changing `step`, `pings` or the RRD archive layout requires migrating or recreating
existing RRD files; back up the data before doing so. Restarting containers with
unchanged configuration preserves collected history.

Gatus checks authentication denial without credentials, authenticated application
access and Apache metrics. Prometheus scrapes
the shared Apache exporter; SmokePing stores latency/loss in RRD and does not
provide a native Prometheus endpoint. Certificator reports to Healthchecks.
