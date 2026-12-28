# Brief: Aperio for more than one person (keycloak)

> Status: PLANNED 2026-12-28, not started. Copied from baiganio-platform `plans/aperio-users/brief-keycloak.md`. Do not edit it here.
> To change it, open an issue in `BaiGanio/baiganio-platform` (template "Change request").
> Master plan: baiganio-platform `plans/aperio-users/README.md` (private).
> Issue: BaiGanio/baiganio-platform#22.
> This brief has all you need. You do not need the platform repo.

## Goal

Aperio must know who its admin is. Add one client role. This changes identity config: ask Lyuben before you start.

## Work

1. **Client role `aperio-admin`** on `aperio-web`, in both realm files (`baiganio`, `baiganio-dev`) and in
   `scripts/migrate-accounts.sh` (safe to run twice). Nobody gets it from the files or the script. The owner gives it by hand.
2. No other change to `aperio-web`. `fullScopeAllowed` stays `false`.
3. `aperio-user` stays owner only until the platform says that Aperio is ready for more people.
4. Docs: `DEV_REALM.md`, `K3SPI5.md`, `ARCHITECTURE.md`, `README.md`.

## Works when (local Docker)

1. A user with both roles has both in `resource_access.aperio-web.roles` of an `aperio-web` token.
2. No user and no default role holds `aperio-admin`.
3. The migration, run twice, gives the same result as the JSON.
