# Webhook runtime secrets

This directory holds the local runtime configuration and PGP keys used by the
webhook service. Its files are intentionally excluded from Git by `.gitignore`,
except for this README.

## Files

- `config.json` contains SMTP, Nextcloud, and PGP settings.
- `recipient-public.asc` contains the recipient's public PGP key.
- `sender-public.asc` contains the sender's public PGP key.
- `sender-private.asc` contains the sender's private PGP key.
- `nextcloud.go` is a standalone Nextcloud Talk test client.
- `.gitignore` prevents credentials and private keys from being committed.

## Configuration

The webhook service reads `CONFIG_FILE` when it is set and otherwise uses
`./secrets/config.json`. The configuration requires:

- SMTP host, port, sender, recipient, and password;
- Nextcloud URL, room token, bot username, and bot password;
- paths to the recipient public key, sender public key, and sender private key;
- the sender private-key passphrase; and
- subject and body values.

Use paths that are valid inside the container. The Helm chart mounts this
directory at `/app/webhook/secrets` through the Secrets Store CSI driver.

## Local Nextcloud test

`nextcloud.go` reads `CONFIG_FILE` or defaults to `./webhook.json`. It requires
the Nextcloud URL, room token, bot username, and bot password from that JSON
file. It sends one fixed test message to the configured room.

Run it from the webhook application directory:

```bash
CONFIG_FILE=./secrets/config.json go run ./secrets/nextcloud.go
```

The standalone program's configuration schema also contains SMTP and PGP
fields, although the current test only uses the Nextcloud fields.

## Security

Never commit `config.json`, PGP keys, passwords, or passphrases. The local
files are ignored by Git; use a secure secret-management workflow for
deployment. In Kubernetes, the chart retrieves the corresponding objects from
OpenBao and exposes them through a `SecretProviderClass`.
