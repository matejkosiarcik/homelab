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
