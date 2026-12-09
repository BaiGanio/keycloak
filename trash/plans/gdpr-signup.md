# Plan: GDPR-ready self sign-up on the `baiganio` realm

Status: **planned, not started** (2026-12-06). Local Docker already has the theme,
sign-up, and the short sign-up form (see "Done so far"). Nothing is deployed.

## 1. Objective

Let people create their own account on the `baiganio` realm with a branded,
GDPR-sound flow (verified email, minimal data, terms and privacy accepted,
self-service view and delete, short log retention), identical in Docker, Azure
and k3s, because self sign-up opens the realm to the public internet and BGAPI
is moving its sign-up here (BGAPI epic #1696).

## 2. Diagram

```mermaid
flowchart LR
  user([Person]) -->|sign up / sign in| login["Login pages<br/>theme: baiganio (H2)"]
  login -->|accept| terms["Terms + privacy pages<br/>repo BaiGanio/legal"]
  login -->|verify email, reset password| smtp["SMTP: SendGrid now<br/>Brevo later"]
  smtp -->|email| user
  vault[("Keycloak vault<br/>smtp password file")] -. read at send time .-> smtp
  user -->|see, edit, delete| account["Account Console<br/>light reskin"]
  account -->|DELETE_ACCOUNT event| events[("Keycloak events<br/>kept 30 days")]
  bgapi["BGAPI"] -->|poll events, client credentials<br/>role: view-events| events
  bgapi -->|delete the person's data| db[("BGAPI databases")]
  bgapi -->|export my data| user
```

## 3. Model recommendation

| Steps | Model | Est. tokens (in / out) | Est. cost | Why |
|---|---|---|---|---|
| 1, 2, 6 (SMTP secret plumbing, realm migration, BGAPI service account with `view-events`) | Opus 5.5 (`claude-opus-5-5`) | ~3M / ~150K | ~$15 (less with cache reads) | Secrets, RBAC and trust boundaries: Fragile Zones in AGENTS.md. |
| 3, 4, 5, 7 (theme delivery, terms page, account reskin, docs) | Sonnet 5.5 (`claude-sonnet-5-5`) | ~2M / ~100K | ~$5 | Routine YAML, FreeMarker, CSS and docs. |

Prices: $4 / $20 per 1M tokens (Opus 5.5), $2 / $10 (Sonnet 5.5). Token counts are rough guesses for Claude Code sessions.

## 4. Steps

Each step has its tests in [`gdpr-signup-tests.md`](gdpr-signup-tests.md).

### Step 1 — Email through SendGrid (SMTP)

- SendGrid side (the owner does this, it is a credential): make an API key with
  **Mail Send only**; verify the sender `no-reply@baiganio.io` (Single Sender, or
  Domain Authentication with DNS records in Cloudflare).
- Keycloak: `smtpServer` = host `smtp.sendgrid.net`, port `587`, STARTTLS,
  auth on, user `apikey`, password **from the Keycloak vault**
  (`${vault.smtp_password}`), from `no-reply@baiganio.io`, display name
  `BaiGanio`. The vault reads a file at send time, so the key is never stored
  in the database or the realm export.
- Docker: Mailpit catches all mail locally (needs the owner's OK to pull the
  image), or SendGrid with a local vault file in a git-ignored folder.
- k3s: new key `smtp-password` in Secret `keycloak-credentials` (made by hand
  on the Pi), mounted as the vault directory. Fragile zone: the key name must
  match on both sides.
- Azure: decide here whether to mount a file vault or keep Azure on hold for
  sign-up (Azure is PoC).
- **Works when:** T1.1–T1.4 pass.
- SendGrid's free trial ends **2027-02-04** (the account goes to "End Of Trial").
  Switch to Brevo before then: only host, port, user, and the vault file change.

### Step 2 — Realm settings, in the realm file and on the live realm

- `k8s/realm/baiganio-realm.json`: `registrationAllowed`,
  `registrationEmailAsUsername`, `verifyEmail`, `resetPasswordAllowed` all
  true; user profile with `firstName` / `lastName` optional;
  `eventsExpiration` 30 days (**done**); `smtpServer` from step 1.
- New `scripts/migrate-signup.sh` (pattern: `scripts/migrate-cosmic-origins.sh`):
  applies the same settings to the live realm, safe to run twice, never prints
  a secret. Realm import does not touch an existing realm.
- Turn `verifyEmail` on only together with working SMTP; otherwise new users
  can never finish sign-up.
- **Works when:** T2.1–T2.4 pass.

### Step 3 — Ship the login theme to k3s and Azure

- k3s: theme files through a kustomize `configMapGenerator` (fonts and CSS as
  binary data, well under 1 MiB) mounted at `/opt/keycloak/themes/baiganio`.
- Azure: `COPY themes/baiganio` in `azure/Dockerfile`.
- `loginTheme: baiganio` in the realm file and the migration script.
- **Blocked:** the hero picture has no licence (issues #16 / #19). Ship without
  it (the CSS falls back to the slate colour), or wait. Never commit
  `hero.jpg`; the repo is public.
- **Works when:** T3.1–T3.3 pass.

### Step 4 — Terms and privacy

- Pages live in repo `BaiGanio/legal` (decision Q4, platform terms decision):
  `https://baiganio.github.io/legal/terms` and
  `https://baiganio.github.io/legal/privacy`.
- Keycloak: required action `TERMS_AND_CONDITIONS` on, as a default action; a
  themed `terms.ftl` that links to both pages.
- Login page footer: links to both pages (replaces the "Privacy" / "Help"
  placeholders of the design).
- **Blocked on Q1** (controller name and contact email); text needs a legal check.
- **Works when:** T4.1–T4.3 pass.

### Step 5 — Account Console: delete account, light reskin

- Required action `delete_account` on; add `account` client role
  `delete-account` to `default-roles-baiganio`.
- Optional profile fields (phone, address) **only when an app uses them**; each
  one listed in the privacy policy.
- Account theme `baiganio` extending `keycloak.v3`: colours, fonts, name.
- **Works when:** T5.1–T5.3 pass.

### Step 6 — BGAPI deletes and exports a person's data

- Contract: done. The accounts brief (`docs/briefs/accounts.md`, change 5)
  holds client `bgapi-events`.
- Keycloak: **built** (2026-12-09). Confidential client `bgapi-events`, client
  credentials only; its service account has only `realm-management` →
  `view-events`. In both realm files; live realm through
  `scripts/migrate-accounts.sh`.
- BGAPI uses `bgapi-events` (not a BGAPI client) to read `DELETE_ACCOUNT` events.
- BGAPI (its own repo, epic #1696): a daily job reads `DELETE_ACCOUNT` events
  and deletes that `sub`'s data; an "export my data" endpoint.
- The job must run more often than the 30-day event retention.
- **Works when:** T6.1–T6.3 pass.

### Step 7 — Docs

See section 6.

## 5. Risks

| Risk | Mitigation |
|---|---|
| Sign-up bots and spam accounts | Email verification (step 1–2); brute-force protection already on; add a captcha or rate limit if spam appears. |
| SendGrid trial ends 2027-02-04, mail stops | Calendar reminder; switch to Brevo before then (step 1). |
| SMTP key leaks through the realm export or DB | Keycloak vault: the key is only a file read at send time. |
| Secret key renamed on one side only | Fragile zone in AGENTS.md; T1.3 checks the mount by name. |
| Live realm not updated (import skips existing realms) | `migrate-signup.sh`, run on the Pi after Flux applies. |
| Unlicensed picture published | Git-ignored; ship without it until #16 / #19 resolve. |
| BGAPI misses delete events (job down > 30 days) | Alert when the job has not run for 2 days; a manual "reconcile" that compares BGAPI users with Keycloak users. |
| `template.ftl` copy drifts on a Keycloak upgrade | Both changes are marked "BaiGanio:"; re-apply on each bump (issue #15). |
| Policy text wrong in law | Legal check before launch; the controller (Q1) signs off. |

## 6. Doc updates (confirm with the owner before writing)

| File | Why |
|---|---|
| `DOCKER.md` | theme mount, `scripts/dev-login-theme.sh`, Mailpit, test users |
| `DEV_REALM.md` | default roles on test users; restart Keycloak before `reset-dev-realm.sh` after editing the file |
| `K3SPI5.md` | new Secret key `smtp-password`, vault mount, theme ConfigMap, `migrate-signup.sh` |
| `AZURE.md` | SMTP and theme in the Azure image |
| `README.md` | `themes/` in the repo contents table |
| `ARCHITECTURE.md` | new trust edge: BGAPI reads Keycloak events |
| `AGENTS.md` | coupling rows: `smtp-password` key, theme ConfigMap |

## Decisions taken (2026-12-06)

| # | Decision |
|---|---|
| Q1 | Data controller: the owner, as a person. Name and contact: **later**. |
| Q2 | Email + password; email is the username; first and last name optional; no phone at sign-up. |
| Q3 | SendGrid now (trial until 2027-02-04), Brevo later. |
| Q4 | Follows the platform terms decision (BaiGanio/baiganio-platform#14): one terms page and one privacy notice for the BaiGanio Account, in repo `BaiGanio/legal` (not the website): `https://baiganio.github.io/legal/terms`, `https://baiganio.github.io/legal/privacy`. Minimum age 16. |
| Q5 | Self-service "delete my account"; BGAPI deletes its data too. |
| Q6 | Login events kept 30 days. |
| Account page | C: light reskin of the Keycloak Account Console now; an app may add its own profile page later through the account API, with password / 2FA / delete sent to Keycloak pages. Never admin rights in an app. |

## Done so far (local Docker only, not committed)

- `themes/baiganio/login/` (design H2), `scripts/dev-login-theme.sh`, theme mount in `docker-compose.yml`.
- Sign-up on, email as username, names optional, events 30 days (local); `eventsExpiration` 30 days in the realm file.
- Dev realm test users get default roles (`dev/realm/baiganio-dev-realm.json`).
- Realm layout question raised: `BaiGanio/baiganio-platform#12`.
