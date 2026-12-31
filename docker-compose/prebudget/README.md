# PreBudget

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/prebudget.png)

PreBudget serves its frontend and icons from the Express backend on port 8080.
Nginx forwards requests to that backend and Gatus checks readiness at `/.health`.

The application mounts `app-data/app/data` at `/homelab/data` and reads its environment from `app-secrets/app.env`.

## Docs

- [Application source](../../docker-images/prebudget/)

## Before initial installation

- Follow the general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
