# Brief: ScroogeCorp UI on its own (keycloak)

> Status: APPROVED 2026-12-16. Copied from baiganio-platform `plans/scrooge-ui/brief-keycloak.md`. Do not edit it here.
> To change it, open an issue in `BaiGanio/baiganio-platform` (template "Change request").
> Master plan: baiganio-platform `plans/scrooge-ui/README.md` (private).
> This brief has all you need. You do not need the platform repo.

## Goal

The ScroogeCorp UI (`https://baiganio.github.io/scrooge-financing/`) signs people in with a new public client, `scrooge-web`.

## Work

1. **Client `scrooge-web`**, in both realm files (`baiganio`, `baiganio-dev`) and in `scripts/migrate-accounts.sh` (safe to run twice).
   Copy the pattern of `baiganio-web` / `cosmic-origins-web`:
   - `publicClient: true`, `standardFlowEnabled: true`, `pkce.code.challenge.method: S256`.
   - `directAccessGrantsEnabled: false`, `implicitFlowEnabled: false`, `serviceAccountsEnabled: false`.
   - Protocol mapper "bgapi-api audience" (`oidc-audience-mapper`, `included.client.audience: bgapi-api`, access token only).
   - Full scope (default), so `resource_access.bgapi-api.roles` is in the token.
   - Redirect URIs and web origins from env, like the other clients (`k8s/keycloak.yaml`):
     `SCROOGE_REDIRECT_URI_PUBLIC=https://baiganio.github.io/scrooge-financing/*`,
     `SCROOGE_REDIRECT_URI_LOCAL=http://localhost:5173/scrooge-financing/*`,
     `SCROOGE_ORIGIN_PUBLIC=https://baiganio.github.io`, `SCROOGE_ORIGIN_LOCAL=http://localhost:5173`.
     Post-logout redirect: the same 2 URIs.
   - No secret. Realm default login theme.
2. Docs: `DEV_REALM.md` (new client), `K3SPI5.md` (migration adds it).

## Works when (local Docker)

1. Code flow with PKCE on `scrooge-web` gives an access token with `aud` holding `bgapi-api`.
2. A user with `bgapi-api` → `user` has it in `resource_access.bgapi-api.roles`.
3. A code request without a PKCE challenge is refused. Password grant is refused.
4. A redirect URI outside the list is refused.
5. The migration, run twice, gives the same result as the JSON.
