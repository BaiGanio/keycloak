# Tests: GDPR-ready self sign-up

Logical tests (no code test suite in this repo). Plan: [`gdpr-signup.md`](gdpr-signup.md).

## 1. Coverage map

| Plan step | Tests |
|---|---|
| 1 SMTP | T1.1–T1.4 |
| 2 Realm settings | T2.1–T2.4 |
| 3 Theme delivery | T3.1–T3.3 |
| 4 Terms and privacy | T4.1–T4.3 |
| 5 Account Console | T5.1–T5.3 |
| 6 BGAPI delete and export | T6.1–T6.3 |

## 2. Test cases

| ID | Setup | Expected | Check |
|---|---|---|---|
| T1.1 | Admin console → Realm settings → Email → "Test connection" | Mail arrives (Mailpit locally, inbox on SendGrid) | Inbox shows the test mail from `no-reply@baiganio.io` |
| T1.2 | `kcadm get realms/baiganio --fields smtpServer` | password shows `${vault.smtp_password}`, not the key | grep for `SG.` finds nothing; realm export has no key |
| T1.3 | k3s: `kubectl -n keycloak exec deploy/keycloak -- ls /opt/keycloak/vault` | vault file named for the realm and key exists | name matches the Secret key mapping |
| T1.4 | Delete the vault file, send a test mail | Keycloak logs an SMTP auth error; no key in logs | logs show no secret value |
| T2.1 | Fresh `docker compose down --volumes && up` | Realm has sign-up on, email as username, names optional, events 30 days | `kcadm get realms/baiganio` fields |
| T2.2 | Run `migrate-signup.sh` twice against Docker | Second run changes nothing, exits 0 | diff of realm JSON before and after the 2nd run is empty |
| T2.3 | Sign up a new user | Verification mail arrives; login blocked until the link is clicked | event `VERIFY_EMAIL`; token has `email_verified: true` |
| T2.4 | Edge: sign up with an email that exists | Clear error, no second account | user count unchanged |
| T3.1 | `kubectl kustomize k8s` and `kubectl apply --dry-run=client -k k8s` | Valid; ConfigMap under 1 MiB | exit 0; size check |
| T3.2 | `az bicep build` + Docker build of `azure/Dockerfile` | Image has `/opt/keycloak/themes/baiganio` | `docker run … ls` |
| T3.3 | Login page without `hero.jpg` | Page renders on the slate colour, no broken image | screenshot |
| T4.1 | New sign-up | Terms page shown before the account is usable; links open the website pages | event `CUSTOM_REQUIRED_ACTION` / terms accepted attribute |
| T4.2 | Decline terms | No usable account; user is not signed in | no session |
| T4.3 | Login page footer | Privacy and terms links work on desktop; reachable on phone | manual check, both sizes |
| T5.1 | Signed-in user → Account Console | Profile, sessions, password visible (no 401) | account API returns 200 |
| T5.2 | "Delete account" | Re-auth asked, then account gone; `DELETE_ACCOUNT` event stored | user not found; event present |
| T5.3 | Account Console look | BaiGanio colours, fonts, name | screenshot |
| T6.1 | `bgapi-events` token | Can read events, cannot change anything | GET events 200; PUT users 403 |
| T6.2 | Delete a test user, run the BGAPI job | BGAPI has no rows for that `sub` | BGAPI DB query |
| T6.3 | Export endpoint for a test user | JSON with all BGAPI data of that user only | compare with DB |

## 3. Test execution order

T1 before T2.3 (sign-up needs mail). T2 before T4 and T5. T5.2 before T6.2.
T3 can run any time.

## 4. Required setup

- Docker Desktop, `jq`, `curl`; `docker compose up -d`; `./scripts/dev-login-theme.sh`.
- Mailpit (local) or a SendGrid key with Mail Send only, in a git-ignored vault file.
- For k3s tests: `kubectl` with access to the Pi (owner runs these).
- Test users: `DEV_REALM.md`; a throwaway email inbox for real-mail tests.
