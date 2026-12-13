# k3s on Raspberry Pi 5

> NOTE: The manifests are ready for their first deployment but have not yet
> completed an end-to-end test on the real cluster. Keep the PostgreSQL PVC
> until backup and restore have also been tested.

## Why Flux is part of this

If you're wondering why a GitOps controller (Flux) is involved at all instead
of GitHub Actions just deploying directly, here's the reasoning:

The Pi sits behind a Cloudflare Tunnel with no exposed Kubernetes API. GitHub's
hosted runners have no network path to it and hold no cluster credentials.
That rules out the simplest model — a GitHub Actions job running
`kubectl apply` straight against the cluster.

There are two realistic ways to bridge that gap:

1. **Install a self-hosted GitHub Actions runner on the Pi itself.** GitHub
   would then dispatch jobs to the Pi directly, and the Pi could `git clone`
   and `kubectl apply` on every push. This is simple to understand, but it
   means untrusted, CI-triggered code executes on a home server with access to
   your cluster credentials — a bigger blast radius than this project wants
   for a home k3s node.
2. **Publish an artifact, let the cluster pull it (GitOps).** GitHub Actions
   never touches the cluster. It only renders the manifests and publishes them
   as an OCI artifact to GHCR. Flux, running as ordinary controllers inside
   k3s, is the thing that actually pulls that artifact and applies it. The Pi
   only ever pulls; nothing on the internet can push into it directly.

This repository uses option 2. Flux is the "pull" half of that split — it is
what lets the Pi remain a client with no exposed control plane and no inbound
CI credentials, while still getting hands-off deployments on every push. Flux
polls the OCI repository on a five-minute interval, so every push is picked up
and deployed automatically with no inbound connection into the Pi.

## Check where the existing Cloudflare Tunnel runs

```bash
sudo systemctl status cloudflared --no-pager
sudo docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
sudo kubectl get pods -A | grep -i cloudflared
```

Commands reporting a missing `cloudflared` service, missing `docker` command,
or no matching Kubernetes pod are useful results rather than failures. Do not
paste the tunnel token, credentials file, certificate, or the contents of
Cloudflare configuration files.

The inspection established that `cloudflared` 2026.7.3 is installed as an
enabled and active host systemd service, not as a Docker container or
Kubernetes workload. The Cloudflare dashboard also reports that this tunnel is
locally managed. Its hostname routes therefore live in the Pi's local
`cloudflared` configuration file and cannot be changed from the dashboard's
Tunnel routes page. The systemd unit runs as user `lk`, starts tunnel
`3i-atlas`, and loads `/home/lk/.cloudflared/config.yml`.

The observed cluster is:

| Item | Observed value |
| --- | --- |
| Node | `jupiter`, k3s v1.35.6+k3s1 |
| Node address | `192.168.0.113` |
| Operating system | Debian 13 on Raspberry Pi 5 |
| Container runtime | containerd 2.2.5-k3s2 |
| Ingress | Traefik with ServiceLB on host ports 80 and 443 |
| Storage class | `local-path`, `WaitForFirstConsumer` |
| Backing filesystem | 458 GB NVMe ext4 root filesystem |

Both pinned container-image indexes contain a Linux ARM64 image. The PostgreSQL
PVC requests 20 GiB from `local-path`; the provisioner creates its backing
directory when the first PostgreSQL pod is scheduled, so a missing
`/var/lib/rancher/k3s/storage` directory before deployment is not itself an
error.

## Coexistence with other PostgreSQL servers

This PostgreSQL does not bind the Pi's port 5432. It has no `hostPort`,
`NodePort`, `LoadBalancer`, or host-network setting. Port 5432 exists only
inside the PostgreSQL pod and its private `ClusterIP` Service in the `keycloak`
namespace.

It can therefore coexist with:

- a PostgreSQL server listening on the Pi host's port 5432;
- PostgreSQL pods listening on port 5432 in other pods;
- a Service named `postgres` in another Kubernetes namespace.

Keycloak connects to the namespace-local `postgres:5432` Service. Changing this
private port would not improve isolation. The separate namespace, Service, pod
network, and dedicated PVC provide the isolation that matters.

## Automatic GitHub-to-Pi deployment

The canonical public hostname in the manifests is `auth.baiganio.io`. Replace
all occurrences of that hostname under `k8s/` before deploying if it is not the
intended hostname.

The Pi is not a GitHub Actions runner and never clones this repository. The
workflow in `.github/workflows/publish-k3s.yml` runs entirely on a disposable
GitHub-hosted runner:

1. it checks out the triggering revision;
2. renders `k8s/` (and the theme files it pulls from `themes/`) into one Kubernetes
   YAML bundle;
3. publishes the bundle to
   `ghcr.io/baiganio/keycloak-manifests:<commit-sha>`;
4. moves the `production` OCI tag to that exact artifact.

Flux runs as ordinary controllers inside k3s and polls that OCI repository on
a five-minute interval. When it sees the `production` tag move, it pulls the
ready artifact from GHCR and applies it — no push mechanism into the cluster
exists, and none is needed. The Pi downloads only the OCI deployment bundle
and the digest-pinned application images.

### One-time Flux and credential bootstrap

Some trust must be established once: install Flux, create the initial database
credentials, and connect its OCI source. These are cluster bootstrap actions,
not application deployments.

After the first workflow publication, make the
`baiganio/keycloak-manifests` GHCR package public. The artifact contains no
credentials.

Install the pinned Flux release on the Pi:

```bash
sudo kubectl apply --server-side \
  -f https://github.com/fluxcd/flux2/releases/download/v2.8.8/install.yaml

sudo kubectl --namespace flux-system wait deployment \
  --all --for=condition=Available --timeout=5m
```

Create the one-time application credentials directly in Kubernetes:

```bash
sudo kubectl create namespace keycloak

read -rsp 'PostgreSQL password: ' KEYCLOAK_POSTGRES_PASSWORD
printf '\n'
read -rsp 'Temporary Keycloak admin password: ' KEYCLOAK_BOOTSTRAP_ADMIN_PASSWORD
printf '\n'
read -rsp 'BGAPI Swagger user password: ' KEYCLOAK_BGAPI_SWAGGER_PASSWORD
printf '\n'
read -rsp 'SendGrid SMTP key (starts with SG.): ' KEYCLOAK_SMTP_PASSWORD
printf '\n'

printf 'postgres-password=%s\nbootstrap-admin-password=%s\nbgapi-swagger-password=%s\nsmtp-password=%s\n' \
  "$KEYCLOAK_POSTGRES_PASSWORD" \
  "$KEYCLOAK_BOOTSTRAP_ADMIN_PASSWORD" \
  "$KEYCLOAK_BGAPI_SWAGGER_PASSWORD" \
  "$KEYCLOAK_SMTP_PASSWORD" |
  sudo kubectl --namespace keycloak create secret generic keycloak-credentials \
    --from-env-file=/dev/stdin

unset KEYCLOAK_POSTGRES_PASSWORD KEYCLOAK_BOOTSTRAP_ADMIN_PASSWORD KEYCLOAK_BGAPI_SWAGGER_PASSWORD KEYCLOAK_SMTP_PASSWORD
```

Apply only the Flux source configuration directly from GitHub:

```bash
curl --fail --silent --show-error --location \
  https://raw.githubusercontent.com/BaiGanio/keycloak/master/k8s/flux/keycloak-sync.yaml |
  sudo kubectl apply -f -
```

Flux syncs from GHCR directly and needs no public ingress of its own. The only
new public hostname this deployment needs is `auth.baiganio.io`, routed
through the same locally managed Cloudflare Tunnel. Because the tunnel is
locally managed, add the hostname mapping on the Pi rather than in the
Cloudflare Tunnel dashboard.

The existing configuration already has an `ingress:` list for SSH, TCP, and
HTTP services followed by an `http_status:404` catch-all. Before editing, the
rule check for `auth.baiganio.io` matches that catch-all, confirming that the
hostname does not yet have an explicit route:

```bash
cloudflared tunnel \
  --config /home/lk/.cloudflared/config.yml \
  ingress rule https://auth.baiganio.io
```

Make a one-time backup, then open the user-owned configuration without `sudo`:

```bash
cp --no-clobber \
  /home/lk/.cloudflared/config.yml \
  /home/lk/.cloudflared/config.yml.before-keycloak

nano /home/lk/.cloudflared/config.yml
```

Under the existing `ingress:` list, insert this rule immediately before the
final `- service: http_status:404` rule:

```yaml
  - hostname: auth.baiganio.io
    service: http://localhost:80
```

Merge the rule into the existing list; do not replace the file or remove its
`tunnel`, `credentials-file`, existing SSH/TCP/HTTP hostname rules, or final
catch-all. Rule order matters because `cloudflared` uses the first match, and
the catch-all must remain last. The service is plain local HTTP, so no origin
certificate or `noTLSVerify` setting is needed; preserve the incoming
`auth.baiganio.io` Host header by not setting an `httpHostHeader` override.

Save and exit Nano, then validate the configuration and confirm the hostname
selects its new rule before restarting the service:

```bash
cloudflared tunnel \
  --config /home/lk/.cloudflared/config.yml \
  ingress validate

cloudflared tunnel \
  --config /home/lk/.cloudflared/config.yml \
  ingress rule https://auth.baiganio.io

sudo systemctl restart cloudflared
sudo systemctl status cloudflared --no-pager
```

Create the public DNS mapping separately. The tunnel is named `3i-atlas`; run
the command as `lk` so `cloudflared` can use the account certificate in that
user's configuration directory:

```bash
cloudflared tunnel route dns 3i-atlas auth.baiganio.io
```

If that command reports a missing account certificate, add the record in the
Cloudflare dashboard under **baiganio.io → DNS → Records → Add record**:

```text
Type:         CNAME
Name:         auth
Target:       <tunnel-UUID>.cfargotunnel.com
Proxy status: Proxied
TTL:          Auto
```

The tunnel UUID is the non-secret `tunnel:` value in the local configuration;
it is not the credential JSON contents.

From then on, every relevant push publishes and deploys automatically. No
runner, repository checkout, or application deployment command runs on the Pi.

Verify the public endpoint:

```bash
curl --fail --show-error \
  https://auth.baiganio.io/realms/baiganio/.well-known/openid-configuration
```

Then open <https://auth.baiganio.io/admin/> and sign in as `admin` with the
temporary bootstrap password. Create and verify a permanent administrator
before deleting the temporary account.

The Deployment mounts the committed realm ConfigMap at
`/opt/keycloak/data/import` and starts Keycloak with `--import-realm`. A fresh
database receives the `baiganio` realm, its clients, and the `swagger@baiganio.io`
Swagger user. That user has only the `viewer` role on `bgapi-api`; its password
is read from the non-committed `bgapi-swagger-password` key in
`keycloak-credentials`.
An existing realm is skipped on restart. Changes to the realm file require an
explicit migration and must not be treated as an automatic Flux overwrite.

### Development-only clean reset

For an early development deployment where no Keycloak data needs to be kept,
delete the namespace and recreate the bootstrap secret before Flux reconciles
the manifests. This deletes the Keycloak PostgreSQL PVC and all realms, users,
sessions, and credentials stored in it. Confirm that the cluster StorageClass
does not retain released volumes if a complete data reset is required.

```bash
sudo kubectl delete namespace keycloak
sudo kubectl wait --for=delete namespace/keycloak --timeout=5m

sudo kubectl create namespace keycloak

read -rsp 'PostgreSQL password: ' KEYCLOAK_POSTGRES_PASSWORD
printf '\n'
read -rsp 'Temporary Keycloak admin password: ' KEYCLOAK_BOOTSTRAP_ADMIN_PASSWORD
printf '\n'
read -rsp 'BGAPI Swagger user password: ' KEYCLOAK_BGAPI_SWAGGER_PASSWORD
printf '\n'
read -rsp 'SendGrid SMTP key (starts with SG.): ' KEYCLOAK_SMTP_PASSWORD
printf '\n'

printf 'postgres-password=%s\nbootstrap-admin-password=%s\nbgapi-swagger-password=%s\nsmtp-password=%s\n' \
  "$KEYCLOAK_POSTGRES_PASSWORD" \
  "$KEYCLOAK_BOOTSTRAP_ADMIN_PASSWORD" \
  "$KEYCLOAK_BGAPI_SWAGGER_PASSWORD" \
  "$KEYCLOAK_SMTP_PASSWORD" |
  sudo kubectl --namespace keycloak create secret generic keycloak-credentials \
    --from-env-file=/dev/stdin

unset KEYCLOAK_POSTGRES_PASSWORD KEYCLOAK_BOOTSTRAP_ADMIN_PASSWORD KEYCLOAK_BGAPI_SWAGGER_PASSWORD KEYCLOAK_SMTP_PASSWORD

sudo kubectl --namespace flux-system annotate ocirepository/keycloak \
  reconcile.fluxcd.io/requestedAt="$(date +%s)" --overwrite

sudo kubectl --namespace flux-system annotate kustomization/keycloak \
  reconcile.fluxcd.io/requestedAt="$(date +%s)" --overwrite
```

Wait for Flux to recreate the workloads, then verify that the realm import
completed before using the demo account.

### Examine the imported configuration on the cluster

First verify the workload, the mounted realm ConfigMap, and the import log:

```bash
sudo kubectl --namespace keycloak get pods,deployments,configmap realm-import

sudo kubectl --namespace keycloak get configmap realm-import -o json |
  jq -r '.data["baiganio-realm.json"]' |
  jq '{realm,clients:[.clients[].clientId],api_roles:[.roles.client."bgapi-api"[].name]}'

sudo kubectl --namespace keycloak logs deployment/keycloak --since=15m |
  grep -E "Realm 'baiganio' imported|Import finished successfully|started in" || true
```

Then verify the public issuer and inspect the live clients and roles. Use a
permanent administrator after the bootstrap account has been retired:

```bash
curl --fail --silent \
  https://auth.baiganio.io/realms/baiganio/.well-known/openid-configuration |
  jq '{issuer,authorization_endpoint,token_endpoint,jwks_uri}'

read -rsp 'Keycloak admin password: ' KEYCLOAK_ADMIN_PASSWORD
printf '\n'
access_token="$(curl --fail --silent \
  --data-urlencode 'client_id=admin-cli' \
  --data-urlencode 'username=admin' \
  --data-urlencode "password=$KEYCLOAK_ADMIN_PASSWORD" \
  --data-urlencode 'grant_type=password' \
  https://auth.baiganio.io/realms/master/protocol/openid-connect/token |
  jq -er .access_token)"
unset KEYCLOAK_ADMIN_PASSWORD

curl --fail --silent \
  -H "Authorization: Bearer $access_token" \
  'https://auth.baiganio.io/admin/realms/baiganio/clients?briefRepresentation=true' |
  jq '[.[].clientId]'

api_client_uuid="$(curl --fail --silent \
  -H "Authorization: Bearer $access_token" \
  'https://auth.baiganio.io/admin/realms/baiganio/clients?clientId=bgapi-api' |
  jq -er '.[0].id')"

curl --fail --silent \
  -H "Authorization: Bearer $access_token" \
  "https://auth.baiganio.io/admin/realms/baiganio/clients/$api_client_uuid/roles" |
  jq '[.[].name]'
```

Expected clients are `bgapi-api`, `bgapi-swagger`, `baiganio-web`,
`cosmic-origins-web`, `cosmic-importer`, `bgapi-web`, `bgapi-events`, and
`aperio-web`; expected API roles are `admin`, `user`, `viewer`, and
`cosmic-import`. A realm made before a client was added does not have it yet:
see
[Add the Cosmic Origins import client to an already-existing realm](#add-the-cosmic-origins-import-client-to-an-already-existing-realm)
and
[Add the accounts clients and settings to an already-existing realm](#add-the-accounts-clients-and-settings-to-an-already-existing-realm).

## Apply login-security settings to an already-existing realm

`k8s/realm/baiganio-realm.json` now carries three login-security settings:
brute-force lockout, a password rule, and event logging. Realm import only
runs the first time a realm is built — Keycloak skips the file on every boot
after that, because the `baiganio` realm already exists in the Pi's
PostgreSQL database. Pushing this file to GitHub, or restarting the pod,
changes nothing on its own. Pick one of the two paths below.

### Path A — no real users on the Pi yet

If the Pi's `baiganio` realm holds only test data, wipe it and let Flux
rebuild it from the updated file. This is the same procedure as
[Development-only clean reset](#development-only-clean-reset) above — it
deletes all users, sessions, and credentials in that realm. Do this only
after confirming with whoever owns any accounts on the Pi.

### Path B — real users are already on the Pi

Keep everyone's accounts and sessions. Push the three settings onto the live
realm with Keycloak's own admin tool, `kcadm.sh`, running inside the pod:

```bash
sudo kubectl --namespace keycloak exec -it deployment/keycloak -- \
  /opt/keycloak/bin/kcadm.sh config credentials \
    --server http://localhost:8080 --realm master --user admin
# enter the Keycloak admin password when prompted

sudo kubectl --namespace keycloak exec -it deployment/keycloak -- \
  /opt/keycloak/bin/kcadm.sh update realms/baiganio \
    -s bruteForceProtected=true \
    -s permanentLockout=false \
    -s failureFactor=5 \
    -s waitIncrementSeconds=60 \
    -s maxFailureWaitSeconds=900 \
    -s maxDeltaTimeSeconds=43200 \
    -s passwordPolicy="length(8) and notUsername and notEmail and upperCase(1) and lowerCase(1) and digits(1) and specialChars(1)" \
    -s eventsEnabled=true \
    -s eventsExpiration=15552000 \
    -s adminEventsEnabled=true \
    -s adminEventsDetailsEnabled=true
```

Then confirm the live realm matches the file:

```bash
sudo kubectl --namespace keycloak exec -it deployment/keycloak -- \
  /opt/keycloak/bin/kcadm.sh get realms/baiganio \
    --fields bruteForceProtected,failureFactor,permanentLockout,passwordPolicy,eventsEnabled,adminEventsEnabled
```

This change lives only in the Pi's database. If the realm is ever wiped and
reimported later (Path A, or a full disaster restore), it comes back
automatically, because the file already carries these settings — nothing
further to do at that point.

## Add the Cosmic Origins import client to an already-existing realm

`k8s/realm/baiganio-realm.json` now carries the `cosmic-importer` client and
the `cosmic-import` role on `bgapi-api`. The import script for Cosmic Origins
uses this client to get a token without a person (client credentials). Only
its service account has `cosmic-import`. Like the login-security settings
above, this does not reach a realm that already exists on the Pi.

Run the migration script on the Pi, from the root of this repo:

```bash
./scripts/migrate-cosmic-origins.sh
# enter the Keycloak admin password when prompted
```

The script uses `sudo kubectl ... exec` into `deployment/keycloak` and runs
`kcadm.sh` there. It is safe to run twice: each step checks first and changes
only what is missing. Its last line shows the service account's `bgapi-api`
roles. Expected: `cosmic-import` only.

The script never sets a secret. Keycloak makes one. Read it in the admin
console: realm `baiganio` → **Clients** → `cosmic-importer` → **Credentials**.
Give it to the import script through its own secret store; never commit it.

Check that the client works (paste the secret when prompted):

```bash
read -rsp 'cosmic-importer secret: ' COSMIC_IMPORTER_SECRET
printf '\n'
curl --fail --silent \
  --data-urlencode 'client_id=cosmic-importer' \
  --data-urlencode "client_secret=$COSMIC_IMPORTER_SECRET" \
  --data-urlencode 'grant_type=client_credentials' \
  https://auth.baiganio.io/realms/baiganio/protocol/openid-connect/token |
  jq -r '.access_token | split(".")[1] | gsub("-"; "+") | gsub("_"; "/") |
    @base64d | fromjson | {aud, roles: .resource_access."bgapi-api".roles}'
unset COSMIC_IMPORTER_SECRET
```

Expected: `"aud": "bgapi-api"` and `"roles": ["cosmic-import"]`.

## Add the accounts clients and settings to an already-existing realm

`k8s/realm/baiganio-realm.json` now carries the accounts brief
(`docs/briefs/accounts.md`, changes 1 to 7):

- the email is the username; first and last name are optional; email checks
  are on (`verifyEmail`);
- the default roles include `account` → `delete-account`, and the required
  action `delete_account` is on, so every user can delete their own account;
- three confidential clients: `bgapi-web` (BGAPI pages), `bgapi-events` (BGAPI
  reads realm events; its service account has only `realm-management` →
  `view-events`), and `aperio-web` (Aperio login; full scope off, so its tokens
  carry only `aperio-web` roles);
- the client role `aperio-web` → `aperio-user`. Nobody gets it from the file.
  The owner gives it by hand.

Sign-up (`registrationAllowed`) and `TERMS_AND_CONDITIONS` stay **off**. They
wait for the legal pages (`https://baiganio.github.io/legal/terms` and
`https://baiganio.github.io/legal/privacy`). On 2026-12-09 both answered 404.

Like the sections above, this does not reach a realm that already exists. Run
the migration script on the Pi, from the root of this repo. It needs `jq`:

```bash
./scripts/migrate-accounts.sh
# enter the Keycloak admin password when prompted
```

It is safe to run twice. Its last lines show:

- the service account roles of `bgapi-events`. Expected:
  `realm-management/view-events` only;
- sign-up and `TERMS_AND_CONDITIONS`. Expected: `false` and
  `enabled=false defaultAction=false`. The script does not change them;
- a warning while the realm has no SMTP server (`smtpServer` is not on the Pi
  yet). With email checks on, a user whose email is not verified cannot log in
  until mail works. If the script counts such users, they stay locked out
  until the SMTP settings come (`trash/plans/gdpr-signup.md`, steps 1 and 2).

The redirect and logout URIs in the script are the same values as the
`BGAPI_WEB_*` and `APERIO_*` variables in `k8s/keycloak.yaml`. Change both or
neither.

The script never sets a secret. Keycloak makes one per client. Read them in
the admin console: realm `baiganio` → **Clients** → `bgapi-web`,
`bgapi-events`, `aperio-web` → **Credentials**. Give the `bgapi-web` and
`bgapi-events` secrets to BGAPI and the `aperio-web` secret to Aperio, through
their own secret stores; never commit them.

Check that `bgapi-events` can read events and nothing else (paste the secret
when prompted):

```bash
read -rsp 'bgapi-events secret: ' BGAPI_EVENTS_SECRET
printf '\n'
events_token="$(curl --fail --silent \
  --data-urlencode 'client_id=bgapi-events' \
  --data-urlencode "client_secret=$BGAPI_EVENTS_SECRET" \
  --data-urlencode 'grant_type=client_credentials' \
  https://auth.baiganio.io/realms/baiganio/protocol/openid-connect/token |
  jq -er .access_token)"
unset BGAPI_EVENTS_SECRET
curl --silent -o /dev/null -w 'events: %{http_code}\n' \
  -H "Authorization: Bearer $events_token" \
  'https://auth.baiganio.io/admin/realms/baiganio/events?max=1'
curl --silent -o /dev/null -w 'users: %{http_code}\n' \
  -H "Authorization: Bearer $events_token" \
  'https://auth.baiganio.io/admin/realms/baiganio/users?max=1'
unset events_token
```

Expected: `events: 200` and `users: 403`.

The `aperio` login theme for `aperio-web` (brief change 10) and the `baiganio`
themes reach the Pi as volumes: see
[The `aperio` login theme on the Pi](#the-aperio-login-theme-on-the-pi) and
[The `baiganio` themes on the Pi](#the-baiganio-themes-on-the-pi).
Let Flux apply the themes before you run the migration script.

## The `aperio` login theme on the Pi

Client `aperio-web` has its own login theme, `aperio` (brief change 10). The
Pi runs the stock Keycloak image, so the theme reaches the Pod as a volume, not
as a new image:

- `kustomization.yaml` makes one ConfigMap, `theme-aperio-login`, from the
  files in `themes/aperio/login/`. That folder stays the one source of truth.
- A ConfigMap key cannot hold a `/`. So `k8s/keycloak.yaml` lists each key
  with its path (`items:`), and mounts the volume at
  `/opt/keycloak/themes/aperio/login`.
- The theme files sit outside `k8s/`. Kustomize refuses that by default, so
  the publish workflow renders with `--load-restrictor=LoadRestrictionsNone`.
  A plain `kubectl kustomize k8s` now fails. Use the flag:

```bash
kubectl kustomize --load-restrictor=LoadRestrictionsNone k8s > /tmp/keycloak-render.yaml
```

- The workflow also starts on a change under `themes/**`.
- The ConfigMap is about 490 KB (limit: 1 MiB). Flux uses server-side apply,
  so the 256 KB `last-applied` limit of client-side `kubectl apply` does not
  matter. Do not `kubectl apply` this bundle by hand.
- Adding a theme file means two edits: the `files:` list in
  `kustomization.yaml` and the `items:` list in `keycloak.yaml`. A key in one
  list but not the other keeps the Pod from starting.
- Keycloak caches themes. A changed theme file reaches the Pod with the new
  Deployment spec; check the page after Flux reports `Ready`.

The theme also changes two behaviours for `aperio-web` only: after a wrong
password the robot's bubble shows an error text instead of the Plato quote, and
the registration page is replaced by "No sign-up here" (no form). The second
is theme-only: sign-up is a realm setting. The live realm has
`registrationAllowed: false` today, so nobody can register anywhere. Once
sign-up is on for other apps, a new account still cannot use Aperio: it has no
`aperio-user` role. Aperio must check that role itself.

Order on the Pi: let Flux apply the bundle first, then run
`scripts/migrate-accounts.sh`. The script sets `login_theme=aperio` on
`aperio-web` only. Check:

```bash
sudo kubectl --namespace keycloak exec deploy/keycloak -- ls /opt/keycloak/themes/aperio/login
```

Expected: `messages`, `resources`, `template.ftl`, `theme.properties`.

Not yet validated on the Pi: the first deployment of this theme is pending.

## The `baiganio` themes on the Pi

The `baiganio` themes are the realm default. Every client without its own
theme uses them. Today that is `baiganio-web`, `cosmic-origins-web`,
`bgapi-web`, and `bgapi-swagger`. `aperio-web` keeps `aperio`. Clients with
no browser login (`bgapi-api`, `bgapi-events`, `cosmic-importer`) show no page.

They reach the Pod the same way as `aperio`, one ConfigMap per theme type:

| ConfigMap | Mounted at | Size |
|---|---|---|
| `theme-baiganio-login` | `/opt/keycloak/themes/baiganio/login` | about 196 KB |
| `theme-baiganio-email` | `/opt/keycloak/themes/baiganio/email` | about 11 KB |
| `theme-baiganio-account` | `/opt/keycloak/themes/baiganio/account` | about 23 KB |

The same rules as for `aperio` apply: `themes/baiganio/` stays the one source
of truth, render with `--load-restrictor=LoadRestrictionsNone`, and a new
theme file needs both the `files:` list and the `items:` list.

`k8s/realm/baiganio-realm.json` sets `loginTheme`, `emailTheme`, and
`accountTheme` = `baiganio`. Keycloak reads that file only when it makes the
realm. The live realm already exists, so step 8 of
`scripts/migrate-accounts.sh` sets the three themes. It sets them only when
Keycloak has loaded the `baiganio` theme; otherwise it prints a warning and
changes nothing.

Step 8 also sets the three themes on realm `master`, so the admin console
login (`/realms/master/...`) uses `baiganio` too. `master` is not in any
realm file: Keycloak makes it on first boot with the stock theme. A rebuilt Pi
shows the stock admin login until the script runs again. The `master` login
page says "Username or email", not "Email", because `master` does not use the
email as the username.

To set them by hand: admin console → realm (`baiganio` or `master`) →
**Realm settings** → **Themes** → Login, Account, Email = `baiganio` → **Save**.

Order on the Pi: let Flux apply the bundle first, then run
`scripts/migrate-accounts.sh`. Check:

```bash
sudo kubectl --namespace keycloak exec deploy/keycloak -- ls /opt/keycloak/themes/baiganio
```

Expected: `account`, `email`, `login`.

Not yet validated on the Pi: the first deployment of these themes is pending.

## Add the SendGrid SMTP key to an existing Secret

A Secret made before email support has no `smtp-password` key. The Deployment
needs it: without it, the new Pod stays in `ContainerCreating` and the old
Pod keeps running. Add the key **before** the change reaches Flux.

`printf` is a shell builtin, so the key is not visible in the process list:

```bash
read -rsp 'SendGrid SMTP key (starts with SG.): ' KEYCLOAK_SMTP_PASSWORD
printf '\n'
printf '{"stringData":{"smtp-password":"%s"}}' "$KEYCLOAK_SMTP_PASSWORD" |
  sudo kubectl --namespace keycloak patch secret keycloak-credentials \
    --type merge --patch-file /dev/stdin
unset KEYCLOAK_SMTP_PASSWORD
```

Check that the key exists and has the right length (prints `69`), without
showing it:

```bash
sudo kubectl --namespace keycloak get secret keycloak-credentials \
  -o jsonpath='{.data.smtp-password}' | base64 -d | wc -c
```

After Flux applies the Deployment, check the vault file in the Pod:

```bash
sudo kubectl --namespace keycloak exec deployment/keycloak -- \
  ls -l /opt/keycloak/vault
```

Expected: one file, `baiganio_smtp__password`. The realm's SMTP settings
(`smtpServer`) are not on the Pi yet; they come with the sign-up migration
(see `trash/plans/gdpr-signup.md`, step 2).

## First architecture

The first deployed architecture is:

```mermaid
flowchart LR
    user["Browser"]
    cloudflare["Cloudflare edge<br/>HTTPS + baiganio.io"]
    tunnel["Existing cloudflared tunnel"]
    ingress["Existing k3s ingress"]
    keycloak["Keycloak<br/>production mode · ARM64"]
    postgres[("PostgreSQL<br/>SSD-backed PVC")]
    github["GitHub push"]
    prepare["GitHub-hosted job<br/>checkout + kustomize"]
    artifact["GHCR OCI bundle<br/>revision-specific + production tag"]
    flux["Flux in k3s<br/>pull + reconcile"]
    registry["Upstream registries<br/>digest-pinned ARM64 images"]

    user -- "HTTPS" --> cloudflare
    cloudflare --> tunnel
    tunnel --> ingress
    ingress --> keycloak
    keycloak --> postgres
    github --> prepare
    prepare --> artifact
    flux -- "poll every 5m, pull ready bundle" --> artifact
    flux -. "server-side reconcile" .-> keycloak
    registry -. "container image pulls" .-> keycloak
    registry -. "container image pulls" .-> postgres
```

Kubernetes resources:

| Resource | First-iteration purpose |
| --- | --- |
| Namespace | Keep the deployment isolated as `keycloak` |
| Secret | Supply database, bootstrap, and SMTP credentials without committing values |
| PostgreSQL workload | Run one PostgreSQL instance in the cluster |
| PostgreSQL PVC | Keep database files on the Pi's SSD |
| Keycloak Deployment | Run one production-mode Keycloak replica initially |
| ClusterIP Services | Expose PostgreSQL internally and Keycloak to ingress |
| Ingress | Route the chosen `baiganio.io` hostname to Keycloak |
| Resource settings | Prevent Keycloak from consuming all 8 GB on a shared Pi |
| Startup/readiness probes | Keep traffic away while Keycloak is starting |

The manifests use the observed `local-path` storage class and Traefik ingress.
PostgreSQL is not exposed outside the cluster. Keycloak requests 1 GiB of
memory and is limited to 2 GiB; PostgreSQL requests 256 MiB and is limited to
1 GiB, leaving capacity for k3s and the Pi's other workloads.

PostgreSQL deliberately sets `PGDATA` to
`/var/lib/postgresql/data/pgdata`, one level below the PVC mount. The
`local-path` provisioner creates the mount root with ownership that the
non-root PostgreSQL process cannot change; using a child directory lets
PostgreSQL create and own its database directory without weakening the
container security context. If PostgreSQL reports `initdb: could not change
permissions of directory "/var/lib/postgresql/data"`, confirm that the
deployed StatefulSet still contains this `PGDATA` setting.

Keycloak consumes the two Secret-backed passwords through the `KCRAW_`
environment-variable prefix. Keycloak otherwise evaluates expressions in
ordinary `KC_` values and can silently alter passwords containing `$`;
`KCRAW_` preserves the exact credential bytes stored in the Kubernetes
Secret.

The SendGrid SMTP key is not an environment variable. The Deployment mounts
only the `smtp-password` key of `keycloak-credentials` as the file
`/opt/keycloak/vault/baiganio_smtp__password` (Keycloak file vault,
`KC_VAULT=file`). The realm stores only `${vault.smtp_password}`, and
Keycloak reads the file when it sends a mail. The key is therefore never in
the database or a realm export. If the Secret has no `smtp-password` key, the
Pod does not start.

## Cloudflare Tunnel and TLS boundary

The configured public hostname is `auth.baiganio.io`. Cloudflare terminates
public HTTPS. The host `cloudflared` service then forwards traffic to the local
k3s Traefik ingress over HTTP.

This can avoid adding cert-manager in the first iteration. It does not remove
the need to configure Keycloak with its public hostname and trusted proxy
headers; otherwise redirects, cookies, issuer URLs, and the Admin Console can
use the wrong scheme or host.

Direct LAN access and access through the public hostname are not automatically
interchangeable. OIDC clients validate the issuer exactly. The public
`https://auth.baiganio.io` issuer should be the canonical identity once the
tunnel is enabled.

## GitHub-to-Pi deployment model

The k3s deployment uses the digest-pinned upstream ARM64-compatible Keycloak
image and mounts the canonical realm file through a generated ConfigMap. The
Azure-only wrapper image is not used in k3s.

GitHub Actions has no Kubernetes credential and cannot access the Pi's
Kubernetes API. Flux has no repository checkout and pulls only the published
OCI artifact, on its own five-minute reconciliation schedule — there is no
push mechanism into the cluster.

Do not use the mutable `latest` tag. A deployment must identify the exact image
that was built, making its state understandable and rollback possible.

## Secrets boundary

Database and Keycloak credentials exist only in the Kubernetes Secret created
during cluster bootstrap; GitHub never receives them. Running
`kubectl get secret ... -o yaml` does not safely reveal or audit a secret; its
values are merely base64-encoded.

SOPS, Sealed Secrets, External Secrets, and a PostgreSQL operator are reasonable
later options for automating secret rotation and database operations.

## Backup and restore

`k8s/backup.yaml` adds a nightly logical backup of the Keycloak database. A
`CronJob` runs `pg_dump` at 02:15 UTC, writes a compressed custom-format dump
to the `postgres-backup` PersistentVolumeClaim, reads the dump back with
`pg_restore --list` to prove it is complete, then deletes dumps older than 14
days. The job reuses the pinned PostgreSQL image and the existing
`keycloak-credentials` Secret, so it adds no new credential.

### What this protects, and what it does not

The `postgres-backup` claim uses the same `local-path` storage class as the
database. Both therefore live on the same node disk. The dumps protect against
a corrupted database, a bad realm migration, and an accidental deletion. They
do not protect against loss of the SSD or the Pi. Copy the dumps off the node,
as described below, before treating this as disaster recovery. The dumps are
not encrypted at rest.

### Inspect the schedule and the last run

```bash
kubectl --namespace keycloak get cronjob postgres-backup
kubectl --namespace keycloak get jobs \
  --selector app.kubernetes.io/name=postgres-backup
kubectl --namespace keycloak logs \
  --selector app.kubernetes.io/name=postgres-backup \
  --tail=20
```

The log of a successful run ends with `wrote and verified /backup/keycloak-<timestamp>.dump`
followed by a listing of the retained dumps.

### Run a backup immediately

```bash
kubectl --namespace keycloak create job \
  --from=cronjob/postgres-backup \
  "postgres-backup-manual-$(date -u +%Y%m%d%H%M%S)"
```

### Copy the dumps off the Pi

The `local-path` provisioner stores the claim in a directory under
`/var/lib/rancher/k3s/storage/` on the node. Find that directory, then stream
it to another machine:

```bash
ssh <pi-host> 'sudo ls -d /var/lib/rancher/k3s/storage/*postgres-backup*'

mkdir -p ~/keycloak-backups
ssh <pi-host> \
  'sudo tar --directory /var/lib/rancher/k3s/storage/<claim-directory> --create --file - .' \
  | tar --directory ~/keycloak-backups --extract --file -
```

Run this on a schedule from the receiving machine. The Pi does not need any
outbound credential for it.

### Restore a dump

Keycloak must not be running during a restore. It caches realm state and
writes sessions continuously.

1. Stop Keycloak and wait for its pod to disappear.

   ```bash
   kubectl --namespace keycloak scale deployment keycloak --replicas=0
   kubectl --namespace keycloak wait --for=delete pod \
     --selector app.kubernetes.io/name=keycloak \
     --timeout=180s
   ```

2. Start a helper pod that mounts the backup claim. The claim is
   `ReadWriteOnce`, so no backup job may be running at the same time.

   ```bash
   kubectl --namespace keycloak apply --filename - <<'EOF'
   apiVersion: v1
   kind: Pod
   metadata:
     name: postgres-restore
     labels:
       app.kubernetes.io/name: postgres-restore
       app.kubernetes.io/part-of: keycloak
   spec:
     restartPolicy: Never
     securityContext:
       fsGroup: 70
       seccompProfile:
         type: RuntimeDefault
     containers:
       - name: restore
         image: postgres:17.10-alpine@sha256:742f40ea20b9ff2ff31db5458d127452988a2164df9e17441e191f3b72252193
         command: ["sleep", "3600"]
         env:
           - name: PGHOST
             value: postgres
           - name: PGDATABASE
             value: keycloak
           - name: PGUSER
             value: keycloak
           - name: PGPASSWORD
             valueFrom:
               secretKeyRef:
                 name: keycloak-credentials
                 key: postgres-password
         volumeMounts:
           - name: backup
             mountPath: /backup
         securityContext:
           allowPrivilegeEscalation: false
           capabilities:
             drop:
               - ALL
           runAsGroup: 70
           runAsNonRoot: true
           runAsUser: 70
     volumes:
       - name: backup
         persistentVolumeClaim:
           claimName: postgres-backup
   EOF

   kubectl --namespace keycloak wait --for=condition=Ready pod/postgres-restore --timeout=120s
   ```

3. Choose a dump and restore it.

   ```bash
   kubectl --namespace keycloak exec postgres-restore -- \
     sh -ec 'ls -1t /backup/keycloak-*.dump'

   kubectl --namespace keycloak exec postgres-restore -- \
     sh -ec 'pg_restore --clean --if-exists --no-owner --no-privileges \
       --dbname="$PGDATABASE" /backup/keycloak-<timestamp>.dump'
   ```

   `--clean --if-exists` drops the existing objects first, so the restore
   replaces the current database rather than merging into it.

4. Remove the helper pod and start Keycloak.

   ```bash
   kubectl --namespace keycloak delete pod postgres-restore
   kubectl --namespace keycloak scale deployment keycloak --replicas=1
   kubectl --namespace keycloak rollout status deployment keycloak --timeout=600s
   ```

   If the dump came from an older Keycloak version, the newer image runs its
   own Liquibase migration during this startup. Allow the full timeout.

5. Confirm the realm answers.

   ```bash
   curl --fail --silent --show-error \
     https://auth.baiganio.io/realms/baiganio/.well-known/openid-configuration \
     > /dev/null && echo "discovery OK"
   ```

### Rehearse the restore

Do the full restore once on the real Pi before you depend on it. A backup that
has never been restored is not a verified backup.

## Relationship to the existing SD-card backup guide

The separate
[`k3s-pi5` SD-card backup example](https://github.com/BaiGanio/k3s-pi5/blob/master/modules/k3s-pi5/sd-card-backup.js)
is useful because it combines logical PostgreSQL dumps with copies of k3s
configuration and persistent-volume data.

It is not automatically compatible with this deployment. Its example contains
assumptions such as a particular `postgres` Deployment, namespace, database
user, `/mnt/k3s-data` path, and application workload names. This Keycloak
deployment may instead use a StatefulSet, a different namespace, a dynamically
provisioned PVC, and different credentials.

The logical `pg_dump` step is now adapted to this deployment and runs on its
own schedule; see `Backup and restore` above. The SD-card guide remains useful
for the cluster-level material that this Keycloak backup does not cover: k3s
configuration and the persistent-volume data of other workloads. Copying live
PostgreSQL data files by itself is not a substitute for a database-consistent
dump.

## Deferred work

The following are intentionally documented but not required to get the first
Pi deployment running:

- encryption at rest for the PostgreSQL dumps;
- an automatic off-node copy of the dumps (the pull is documented under
  `Backup and restore`, but nothing schedules it yet);
- a restore rehearsed on the real Pi (the procedure is documented, not yet
  executed);
- multi-node replicated storage or highly available PostgreSQL;
- automated discovery, Admin Console, login, and token smoke tests;
- rehearsed Keycloak and PostgreSQL upgrade and rollback procedures;
- disaster-recovery drills for loss of the node or SSD;
- secret-management operators;
- cert-manager, unless the observed ingress/tunnel layout requires origin TLS;
- multiple Keycloak replicas and load testing.

These items become meaningful only after the initial workload, storage,
hostname, ingress, and deployment flow are verified on the real Pi.
