# Crossroad

![diagram](../../docs/diagrams/out/apps/crossroad.png)

## Docs

For general homepage docs go to [homepage](../homepage/README.md).

When adding or changing a Crossroad type, update the list of selected types in `docker-images/crossroad/app/config/app/build.sh`.
After changing server or application configuration, regenerate the app list before building the image:

```sh
sh './docker-images/crossroad/app/config/app/build.sh'
```

## Before initial installation

- Follow general [guide](../../docs/Checklist%20for%20new%20docker-apps.md)

## After initial installation

N/A
