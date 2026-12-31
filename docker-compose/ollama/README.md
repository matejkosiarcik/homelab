# Ollama

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/ollama.png)

Ollama serves its model API through Nginx on the instance URL.
The internal API listens on port 11434.
Gatus checks the endpoint with the `homelab-viewer` account.

Downloaded models persist in `app-data/app/data`, mounted at `/home/homelab/.ollama`.
Use that same mount when pulling models with a temporary container.

## Docs

- Docs:
    - Install instructions: <https://ollama.com/blog/ollama-is-now-available-as-an-official-docker-image>
    - Models: <https://ollama.com/search>
- DockerHub: <https://hub.docker.com/r/ollama/ollama>

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

- Download models:

```sh
docker run --rm --interactive --tty --entrypoint /bin/sh --volume "${PWD}/app-data/app/data:/home/homelab/.ollama:rw" ollama-app -c '(ollama serve &) && sleep 10 && ollama pull <model>'
# Replace <model> with eg. deepseek-r1:1.5b
```
