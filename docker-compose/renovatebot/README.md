# RenovateBot

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/renovatebot.png)

Renovate checks the configured repositories for dependency updates.
At startup the container validates its configuration with a dry run and waits for RunWisp to start jobs.

Nginx serves RunWisp at `/runwisp/`.
RunWisp keeps its data in `app-data/runwisp/data` and uses SockGuard and the Docker socket proxy
to execute jobs in the Renovate container.

## Docs

- Docs: <https://docs.renovatebot.com>
    - Self hosted examples: <https://docs.renovatebot.com/examples/self-hosting>
    - Self hosted config docs: <https://docs.renovatebot.com/self-hosted-configuration>
    - Running guide: <https://github.com/renovatebot/renovate/blob/main/docs/usage/getting-started/running.md>
- GitHub: <https://github.com/renovatebot/renovate>
- DockerHub: <https://hub.docker.com/r/renovate/renovate>
- RunWisp: <https://docs.runwisp.com>

## Secrets

Generate the following values and store them in SOPS:

- `runwisp.api_token`: `openssl rand -hex 32`
- `runwisp.viewer_api_token`: `openssl rand -hex 32`

Store the development viewer password in `runwisp.viewer_user`; it is used as written.

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)
- Configure access tokens
    - `RENOVATEBOT_TOKEN` is token for your specific Git host - GitHub/GitLab/...
    - `RENOVATE_GITHUB_COM_TOKEN` is for `github.com` - It is _required_ even if targeting other Git hosts, such as
      `gitlab`.
      For more see subsection <https://github.com/renovatebot/renovate/blob/main/docs/usage/getting-started/running.md#githubcom-token-for-changelogs>.
      This should be a readonly token with access to public repositories and packages.

## After initial installation

N/A
