# Data optimization

## Description

Compose architecture diagram:

![Compose architecture diagram](../../docs/diagrams/out/apps/data-optimization.png)

The optimization job runs every four hours starting at midnight in the _Europe/Bratislava_ time zone.
It selects an optimizer based on the file type and reports files that grow during processing.

The stack keeps scheduler logs in `app-logs/app/cron` and job output in `app-logs/app/default`.
The route to port 8080 is a placeholder.

## Docs

- [Optimization job](../../docker-images/data-optimization/app/src/main.ts)
- [Schedule](../../docker-images/data-optimization/app/crontab.cron)

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
