# Private queue relay deployment

This is the reproducible bootstrap path for the dedicated Ubuntu 24.04 `queue-relay` Lightsail instance.

The host receives no personal AWS credentials and the application never binds a public port directly.
Node listens on `127.0.0.1:4317`; Nginx terminates TLS on 443 and proxies to it.
The host firewall and Lightsail firewall both leave SSH and HTTP closed.

## 1. Prepare the release

Use the Lightsail browser-based SSH session from the AWS console to run the following on the relay.
This path does not create or copy an SSH private key.
Set `RELEASE_SHA` to the verified full Git commit ID before staging.
Keep inbound TCP 80 closed on the Lightsail firewall throughout the deployment.

```bash
sudo mkdir -p /opt/queue-relay
sudo git clone --no-checkout \
  https://github.com/Freddy-S3/agent-agnostic-harness.git /opt/queue-relay/release
sudo git -C /opt/queue-relay/release checkout --detach "${RELEASE_SHA:?Set RELEASE_SHA first}"
sudo bash /opt/queue-relay/release/deploy/queue-relay/bootstrap.sh stage
```

Stage is intentionally loopback-only.
Verify that it returns 401 before making a DNS or TLS change:

```bash
curl -i http://127.0.0.1:4317/
sudo systemctl --no-pager --full status queue-relay.service
```

The generated token and encrypted-snapshot key are stored in `/etc/queue-relay/queue-relay.env` with mode 0600.
The token is never committed, logged by the bootstrap script, or sent to the browser until the owner enters it on the unlock page.

## 2. Point the private hostname at the existing static IP

Only after the authenticated loopback check succeeds, create the single Route 53 A record:

```powershell
aws route53 change-resource-record-sets `
  --hosted-zone-id Z0486266VR1UTIWTG4VW `
  --profile AdministratorAccess-787400111062 `
  --change-batch '{"Changes":[{"Action":"UPSERT","ResourceRecordSet":{"Name":"queue.alazyengineer.com.","Type":"A","TTL":60,"ResourceRecords":[{"Value":"34.233.45.105"}]}}]}'
```

The two existing Amplify records are unrelated and must not be changed.

## 3. Activate TLS and the public private portal

After the A record resolves to `34.233.45.105`, allow public TCP 443 in the Lightsail firewall and run activation from the same browser session.
The relay uses IPv4 for the TLS-ALPN challenge, so publish the A record for this bootstrap.

```bash
getent ahostsv4 queue.alazyengineer.com
sudo QUEUE_DOMAIN=queue.alazyengineer.com \
  bash /opt/queue-relay/release/deploy/queue-relay/bootstrap.sh activate
```

On a fresh host, `uacme` and `ualpn` obtain a Let's Encrypt certificate through TLS-ALPN on port 443.
Set `CERTBOT_EMAIL` when invoking activation if the first ACME account registration should include an address.
The script configures Nginx and UFW, verifies the unauthenticated HTTPS response is 401, and installs a daily renewal timer for certificates it manages.
The timer checks the certificate daily and temporarily gives port 443 to the challenge listener when the certificate has 30 days or less left.
It starts Nginx again after issuance or a failed challenge.
An existing valid, externally managed certificate and key under `/etc/letsencrypt/live/$QUEUE_DOMAIN` keep their original paths and renewal configuration.

Verify from the local workstation:

```powershell
aws lightsail get-instance-port-states --instance-name queue-relay --region us-east-1 --profile AdministratorAccess-787400111062
curl.exe -I https://queue.alazyengineer.com/
```

The expected public state is one open TCP range: 443.
For a relay-managed certificate, verify `systemctl list-timers queue-relay-tls-renew.timer` from the host management session.
The first browser visit shows the unlock form; use the token from the protected env file through the console session, then let the browser retain the HttpOnly cookie.

## Queue synchronization

The relay stores `QUEUE-PC.md`, `QUEUE-PHONE.md`, and `ANSWERS.jsonl` in its persistent queue directory.
Bootstrap enables the sync API with `QUEUE_SYNC_ENABLED=1`.
Its requests use the owner token in the `Authorization: Bearer` header over HTTPS.
The browser unlock cookie applies to the dashboard and its action routes.

The Review inbox reads open PRs and their checks through GitHub CLI. To enable it on the relay, set `GH_TOKEN` in `/etc/queue-relay/queue-relay.env` with read access to pull requests, checks, and commit statuses for the repositories Q should show. Restart `queue-relay.service`, then open the authenticated dashboard and check the GitHub timestamp and coverage in **Review inbox**. Queue controls remain available when repository access is incomplete.

- `GET /api/sync` returns `{ "files": { ... } }` for the three filenames. Each entry is `null` when absent, or `{ "sha256": "…", "content": "…" }`. The digest covers the exact UTF-8 bytes, including newline style and any BOM.
- `PUT /api/sync/<filename>` accepts the raw UTF-8 file up to 4 MiB. Send `If-None-Match: *` to create a missing file or `If-Match: "<sha256>"` to replace a known revision. Successful writes return the persisted digest in `ETag` and the JSON `sha256` field.
- A `412` response means the expected revision differs from the relay's copy. Fetch the current copy and reconcile before another write. Portal answers and machine updates share the same queue files and write lock.

## Adapter configuration

Cloud and desktop delivery are optional authenticated HTTPS adapters.
Configure their capability JSON and bearer tokens in `/etc/queue-relay/queue-relay.env` only when the corresponding host has been separately authorized:

```text
QUEUE_CLOUD_CAPABILITIES={"available":true,"repositories":["https://github.com/Freddy-S3/agent-agnostic-harness"],"tools":["queue-actions"]}
QUEUE_CLOUD_ADAPTER_URL=https://authorized-cloud-adapter.example/queue-actions
QUEUE_CLOUD_ADAPTER_TOKEN=<adapter-secret>
QUEUE_DESKTOP_CAPABILITIES={"available":true,"repositories":["C:/Users/faruk/Repo/agent-agnostic-harness"],"tools":["queue-actions"]}
QUEUE_DESKTOP_ADAPTER_URL=https://authorized-desktop-adapter.example/queue-actions
QUEUE_DESKTOP_ADAPTER_TOKEN=<adapter-secret>
```

An adapter is selected only when both its capability record and its authenticated endpoint are configured.
The portal sends one action with its idempotency key and never runs shell, merge, deploy, secret, billing, or public-publishing commands.
Missing or unavailable adapters leave the action durable and deferred.

## Recovery

To stage a new release, replace `/opt/queue-relay/release` with a fresh HTTPS clone and rerun `bootstrap.sh stage`.
The queue data and secrets remain under `/var/lib/queue-relay/queue` and `/etc/queue-relay`.
Do not open SSH as a standing workaround; use the Lightsail browser session for a bounded bootstrap and re-check that only 443 is open afterward.
