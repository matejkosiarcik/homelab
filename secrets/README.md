# SOPS Secrets

Commands to work with SOPS:

```sh
cd "$(git rev-parse --show-toplevel)/secrets"
```

## Initial setup

```sh
# Generate key (only once)
age-keygen -o './keys/<key>.txt'
```

## Encryption

```sh
# Encrypt files
for dir in dev prod; do
  sops --encrypt --config './.sops.yml' "./${dir}/secrets.raw.yml" >"./${dir}/secrets.enc.yml"
done
```

## Decryption

```sh
# Add encryption key to environment
export SOPS_AGE_KEY_FILE="$(git rev-parse --show-toplevel)/secrets/keys/local.txt"

# Decrypt files
for dir in dev prod; do
  sops --decrypt --config './.sops.yml' "./${dir}/secrets.enc.yml" >"./${dir}/secrets.raw.yml"
done

# Remove encryption key from environment
unset SOPS_AGE_KEY_FILE
```

## Runtime secret selection

The secrets helper reads `dev/secrets.enc.yml` by default and `prod/secrets.enc.yml` in production mode. Individual
lookups marked `dev=prod` also use production secrets in development. On CI, production secret lookups return empty
strings without reading the production secrets file. Empty strings are valid values; missing keys are errors. CI jobs
need a SOPS key that can decrypt the development secrets file.

The `SECRETS_SOPS_AGE_KEY` variable in CircleCI and GitHub Actions contains the base64-encoded age key file, with no
line breaks in the encoded value.
