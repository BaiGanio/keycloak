# Brief: BaiGanio Account (keycloak)

> Status: APPROVED 2026-12-08. Copied from baiganio-platform `plans/accounts/brief-keycloak.md`. Do not edit it here.
> To change it, open an issue in `BaiGanio/baiganio-platform` (template "Change request").
> Master plan: baiganio-platform `plans/accounts/README.md` (private).
> Issues: BaiGanio/baiganio-platform#10, #11, #12, #13, #14, #15.
> This brief has all you need. You do not need the platform repo.

## Goal

One realm, `baiganio`, holds every person of every BaiGanio app. People sign up, sign in,
change security settings and delete their account in Keycloak. Three new clients:
`bgapi-web` (BGAPI pages), `bgapi-events` (BGAPI reads delete events), `aperio-web` (Aperio login).

Read `AGENTS.md` first. This changes identity trust config, so "Ask first" applies:
Lyuben approved the values below on 2026-12-08. Ask again to change any value.

## Realm layout (BaiGanio/baiganio-platform#12)

- One realm, `baiganio`. No realm `eger`. No new realm now.
- Rule: a new realm only for a group that must be fully apart (other company, other rules).
- A machine caller gets its own confidential client, client credentials only, smallest role.

## Changes

Make each change in **both** `k8s/realm/baiganio-realm.json` and `dev/realm/baiganio-dev-realm.json`, in the same commit.

1. **Sign-up.** `registrationAllowed: true`, `verifyEmail: true`, `registrationEmailAsUsername: true`.
   First and last name optional. No phone. Keep the password policy and brute-force settings.
2. **Default roles.** `default-roles-baiganio` = Keycloak's own roles + `account` → `delete-account`.
   **No** `bgapi-api` role. **No** `aperio-user`.
3. **Required actions.** `delete_account` on. `TERMS_AND_CONDITIONS` on as a default action **only when the
   legal pages exist** (`https://baiganio.github.io/legal/terms`, `https://baiganio.github.io/legal/privacy`). Until then: in the dev realm only.
4. **Client `bgapi-web`.** Confidential. `standardFlowEnabled: true`, PKCE `S256`,
   `directAccessGrantsEnabled: false`, `serviceAccountsEnabled: false`.
   - Redirect: `https://api.baiganio.io/signin-oidc`, dev realm `https://localhost:44364/signin-oidc`.
     No Azure App Service host.
   - Post-logout: the same hosts + `/signout-callback-oidc`. No web origins.
   - Mapper: client roles of `bgapi-api`, "Add to ID token" on.
   - Use the realm's placeholder pattern for URIs, as the other clients do.
5. **Client `bgapi-events`.** Confidential. `serviceAccountsEnabled: true`, `standardFlowEnabled: false`,
   `directAccessGrantsEnabled: false`. Its service account gets only `realm-management` → `view-events`.
6. **Client `aperio-web`** and its client role **`aperio-user`**. Confidential. `standardFlowEnabled: true`,
   `directAccessGrantsEnabled: false`, `serviceAccountsEnabled: false`.
   - Redirect: `https://aperio.live/oauth2/callback`, dev realm `http://localhost:4180/oauth2/callback`. No web origins.
   - Audience mapper `aperio-web` (oauth2-proxy checks `aud`). Client roles in the access token.
   - No user gets `aperio-user` in the JSON. The owner gives this role by hand.
7. **Secrets.** Real realm: none in the JSON. Dev realm: `bgapi-web-secret`, `bgapi-events-secret`, `aperio-web-secret`.
8. **Live realm.** One migration script `scripts/migrate-accounts.sh` (`kcadm`), safe to run twice. Lyuben runs it.
   Do not turn on sign-up on the Pi before the legal pages exist.
9. **Docs.** `DEV_REALM.md` (clients, secrets), `K3SPI5.md` (migration), `ARCHITECTURE.md`
   (BGAPI reads events; Aperio trusts the realm), `README.md`. Update `trash/plans/gdpr-signup.md`:
   Q4 follows the platform terms decision; step 6 uses `bgapi-events`.

## Profile pages and security actions (BaiGanio/baiganio-platform#13)

Rules for every app:
- An app never takes a password, a 2FA code or secret. It never calls the admin API for a user.
- Security buttons start Keycloak with `kc_action`: `UPDATE_PASSWORD`, `CONFIGURE_TOTP`, `delete_account`.
  Later: `webauthn-register-passwordless`, `UPDATE_EMAIL`.
- First and last name: the user's own token, Account API `/realms/baiganio/account`.
- Rich profile data: BGAPI, keyed by `sub`. Not in Keycloak.

## Terms and privacy (BaiGanio/baiganio-platform#14)

One terms page and one privacy notice for the BaiGanio Account. The login footer links both.
`TERMS_AND_CONDITIONS` shows them at sign-up. Minimum age: **16**.
- Terms: `https://baiganio.github.io/legal/terms`
- Privacy: `https://baiganio.github.io/legal/privacy` (repo `BaiGanio/legal`, not the website)

## Works when (local Docker)

1. `./scripts/reset-dev-realm.sh` runs. Both JSON files parse.
2. A new sign-up must check its email. Its access token has no `bgapi-api` role and no `aperio-user`.
3. `bgapi-web`: code flow with PKCE gives an ID token with `resource_access.bgapi-api.roles`.
   Password grant and client credentials are refused. A redirect URI not in the list is refused.
4. `bgapi-events`: client credentials give a token that can read events (`GET /admin/realms/baiganio-dev/events`)
   and gets 403 on users (`GET /admin/realms/baiganio-dev/users`).
5. `aperio-web`: a user with `aperio-user` gets it in `resource_access.aperio-web.roles` and `aud` holds `aperio-web`.
6. `kc_action=UPDATE_PASSWORD` and `kc_action=delete_account` on `baiganio-web` work and send back `kc_action_status`.
   A delete makes a `DELETE_ACCOUNT` event.
7. `bgapi-swagger`, `bgapi-api`, `cosmic-importer`, `dev-cli` still work.
8. The migration, run twice on a fresh realm, gives the same result as the JSON.

## Out of scope

Realm `eger`. Passkeys and change-email. Cosmic Origins accounts.
