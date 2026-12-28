# Brief: BaiGanio Account (keycloak)

> Status: APPROVED 2026-12-08. Changed 2026-12-09 (#16, #17), 2026-12-16 (#18, #19, #21), 2026-12-28 (#25). Copied from baiganio-platform `plans/accounts/brief-keycloak.md`. Do not edit it here.
> To change it, open an issue in `BaiGanio/baiganio-platform` (template "Change request").
> Master plan: baiganio-platform `plans/accounts/README.md` (private).
> Issues: BaiGanio/baiganio-platform#10, #11, #12, #13, #14, #15, #16, #17, #18, #19, #21, #25.
> This brief has all you need. You do not need the platform repo.

## Goal

One realm, `baiganio`, holds every person of every BaiGanio app. People sign up, sign in,
change security settings and delete their account in Keycloak. Three new clients:
`bgapi-web` (BGAPI pages), `bgapi-events` (BGAPI reads delete events), `aperio-web` (Aperio login).
Two new login themes: `aperio` for client `aperio-web` only; `bgapi` for clients `bgapi-web` and `bgapi-swagger` only.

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
6. **Client `aperio-web`** and its client role **`aperio-user`**. Confidential. `standardFlowEnabled: true`, PKCE `S256`,
   `directAccessGrantsEnabled: false`, `serviceAccountsEnabled: false`. Aperio checks the login itself (no proxy).
   - Redirect: `https://aperio.live/auth/callback`, dev realm `http://localhost:3000/auth/callback` and `http://localhost:31337/auth/callback` (BaiGanio/baiganio-platform#25). No web origins.
   - Post-logout: `https://aperio.live/`, dev realm `http://localhost:3000/` and `http://localhost:31337/`.
   - Audience mapper `aperio-web`. `fullScopeAllowed: false`: the token carries only `aperio-web` roles and `aud: aperio-web`.
     Aperio checks `aud` holds `aperio-web` and `azp` is `aperio-web`. Client roles in the access token (BaiGanio/baiganio-platform#19).
   - Login theme: client attribute `login_theme: aperio` (change 10).
   - No user gets `aperio-user` in the JSON. The owner gives this role by hand.
7. **Secrets.** Real realm: none in the JSON. Dev realm: `bgapi-web-secret`, `bgapi-events-secret`, `aperio-web-secret`.
8. **Live realm.** One migration script `scripts/migrate-accounts.sh` (`kcadm`), safe to run twice. Lyuben runs it.
   Do not turn on sign-up on the Pi before the legal pages exist.
9. **Docs.** `DEV_REALM.md` (clients, secrets), `K3SPI5.md` (migration), `ARCHITECTURE.md`
   (BGAPI reads events; Aperio trusts the realm), `README.md`. Update `trash/plans/gdpr-signup.md`:
   Q4 follows the platform terms decision; step 6 uses `bgapi-events`.
10. **Login theme `aperio`** (BaiGanio/baiganio-platform#17). New folder `themes/aperio/login`.
   - Design: aperio repo `design/keycloak-login/login.html` (https://github.com/BaiGanio/aperio/blob/master/design/keycloak-login/login.html).
     Mascot: aperio `docs/assets/mascot/robot-aurora-512.png`.
   - Fonts Electrolize and DM Sans, served from the theme, not from Google Fonts.
   - Footer: "Secured by ${realm.displayName}" **and** the terms and privacy links (see Terms and privacy below).
     The design does not have the links yet. They are required.
   - Language picker from the realm locales. Below 1100 px: no robot, form centered. Respect reduced motion.
   - Set it on `aperio-web` only, in both realm files and in the migration. Other clients keep their theme.
   - On the Pi, Keycloak runs the stock image with no theme folder (only local Docker mounts `themes/baiganio`).
     Pick how themes reach the Pi (own image or a volume) and write it in `K3SPI5.md`.
     Set `login_theme` on the live realm only after the theme is there.
11. **Login theme `bgapi`** (BaiGanio/baiganio-platform#21). New folder `themes/bgapi/login`.
   - Set it on `bgapi-web` **and** `bgapi-swagger`, in both realm files and in the migration. Other clients keep their theme.
   - Design: BGAPI repo (Azure DevOps `teamkepler/BGAPI`, private) `Docs/design/keycloak-login/login.html`, option A "Twins".
     Local copy: `~/Projects/TeamKepler/BGAPI`. The facts below are enough when you cannot open it.
   - Colors, always dark: background `#10100f`, text `#f5f1e8`, soft text `#c4c0b6`, muted `#aaa79e`, lines `#34352f`, accent lime `#d8f36b`.
   - Left: the "twins" picture, BGAPI `APIs/BGAPI/wwwroot/images/app/twins-bizarre.jpg` (480×669). Copy it into the theme
     (it is already public on the BGAPI home page). Show the **whole** picture, never cropped; square corners, 1 px border `#34352f`,
     `filter: saturate(.72) contrast(1.04)`. "Blink" animation, 7 s; at 96 %: `saturate(.4) contrast(1.15) brightness(.85)`.
     Off under `prefers-reduced-motion`. Caption: "The twins are still watching. They just want to see your token."
   - Right: wordmark "BGAPI" (BG in lime); status line "up, running, mildly haunted" with a lime dot; heading "Who goes there?";
     text "Sign in to open Swagger, GraphQL and the back office."; the form; lime pill button "Sign in".
   - Fonts Baloo 2 (wordmark, heading, button), Comfortaa (text), JetBrains Mono (status line). Served from the theme, not from Google Fonts.
   - Footer: "Secured by ${realm.displayName}" **and** the terms and privacy links (see Terms and privacy below).
   - Below 1100 px: no picture, form centered.
   - **No sign-up.** Hide the "New user? Register" link. `register.ftl`: a short "No sign-up here" page with a
     "Back to sign in" button, as the `aperio` theme does.
   - On the Pi: same way as the `aperio` theme (a volume). Set `login_theme` on the live realm only after the theme is there.

## Profile pages and security actions (BaiGanio/baiganio-platform#13)

Rules for every app:
- An app never takes a password, a 2FA code or secret. It never calls the admin API for a user.
- Security buttons start Keycloak with `kc_action`: `UPDATE_PASSWORD`, `CONFIGURE_TOTP`, `delete_account`.
  Later: `webauthn-register-passwordless`, `UPDATE_EMAIL`.
- After a delete, the app gets no status. The next visit is a person with no session (BaiGanio/baiganio-platform#18).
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
   The token has no `bgapi-api` roles and no `aud: bgapi-api`, also for a user who has `bgapi-api` roles.
   A code request without a PKCE challenge is refused. Logout goes back to `http://localhost:3000/` or `http://localhost:31337/`.
6. `kc_action=UPDATE_PASSWORD` on `baiganio-web` works and sends back `kc_action_status`.
   `kc_action=delete_account` deletes the user and makes a `DELETE_ACCOUNT` event; Keycloak then shows its own page
   and does not go back to the app. A cancel sends back `kc_action_status=cancelled`.
7. `bgapi-swagger`, `bgapi-api`, `cosmic-importer`, `dev-cli` still work.
8. The migration, run twice on a fresh realm, gives the same result as the JSON.
9. The `aperio-web` login page shows the `aperio` theme, with the terms and privacy links in the footer.
   The `bgapi-web` and `bgapi-swagger` login pages show the `bgapi` theme, with the same footer links and no "Register" link;
   the register page shows "No sign-up here". The `baiganio-web` login page does not change.

## Out of scope

Realm `eger`. Passkeys and change-email. Cosmic Origins accounts.
