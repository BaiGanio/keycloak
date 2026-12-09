# Architecture: this Keycloak instance and the rest of BaiGanio

This is the logical relationship between this repo (a single, shared Keycloak
instance) and every other BaiGanio application: their clients, their protected
APIs, and their databases. It is environment-agnostic — the same trust shape
holds whether Keycloak is running via `DOCKER.md`, `AZURE.md`, or `K3SPI5.md`.
For the concrete deployment topology of a specific environment, see that
environment's own guide (`K3SPI5.md` has the k3s/Flux diagram, `AZURE.md` has
the Azure resource diagram).

## Trust model in one picture

```mermaid
flowchart LR
    subgraph kc["This repo: shared Keycloak"]
        keycloak["Keycloak<br/>Login · Sessions · Tokens"]
        kcdb[("Identity database<br/>(realms, users, sessions)")]
        keycloak <--> kcdb
    end

    subgraph apps["BaiGanio applications"]
        swagger["Swagger UI<br/>bgapi-swagger"]
        baiganio["BaiGanio<br/>baiganio-web"]
        cosmic["Cosmic Origins<br/>cosmic-origins-web"]
        aperio["Aperio<br/>aperio-web"]
        swagger -- "Bearer access token" --> api
        baiganio -- "Bearer access token" --> api
        cosmic -- "Bearer access token" --> api
    end

    api["bgapi<br/>bgapi-api · bgapi-web pages"]
    db[("Application database")]
    api --> db

    swagger -- "OIDC redirect" --> keycloak
    baiganio -- "OIDC redirect" --> keycloak
    cosmic -- "OIDC redirect" --> keycloak
    keycloak -- "ID / access tokens" --> swagger
    keycloak -- "ID / access tokens" --> baiganio
    keycloak -- "ID / access tokens" --> cosmic
    aperio -- "OIDC redirect (code + PKCE)" --> keycloak
    keycloak -- "ID / access tokens (aud aperio-web only)" --> aperio
    api -- "OIDC redirect (bgapi-web)" --> keycloak
    api -- "read events (bgapi-events, client credentials)" --> keycloak

    api -. "issuer + signing-key + audience validation" .-> keycloak
```

## What this means for security

The threat this whole setup is designed to guard against: **unauthenticated
access to a protected API sitting in front of an app's database.** Each app's
database is never meant to be reachable directly from the public internet or
from a client — only through that app's own API, and that API's job is to
reject any request that doesn't carry a valid, non-expired, correctly-signed
token issued by this Keycloak instance for the right issuer/realm.

Concretely, each downstream app needs:

- **A client** registered in this Keycloak (public client for browser/mobile,
  confidential client for server-to-server), which redirects users here for
  login and never sees their password.
- **A protected API** that validates the bearer token's signature and issuer
  against this Keycloak's OIDC discovery document — not just checks "a token
  was present."
- **A database reachable only from that app's own API** — never exposed
  publicly, never trusting a client-supplied identity claim without the token
  behind it.

Blast radius if this instance is compromised: **every** app that trusts it,
since they all validate tokens against the same issuer. That is the reason
`Fragile / No-Touch Zones` in `AGENTS.md` treats OIDC/issuer trust config and
credential values as ask-first, not act-freely.

## Current provisioning

The committed `baiganio` realm is imported on first boot in Docker, Azure, and
k3s. It contains:

- three public PKCE browser clients: `bgapi-swagger`, `baiganio-web`,
  `cosmic-origins-web`;
- the `bgapi-api` resource client with `admin`, `user`, `viewer`, and
  `cosmic-import` client roles;
- `cosmic-importer`: client credentials, only `cosmic-import`;
- `bgapi-web`: confidential, code + PKCE, for BGAPI's own server pages. Its
  ID token holds the `bgapi-api` roles;
- `bgapi-events`: client credentials. Its service account has only
  `realm-management` → `view-events`. **BGAPI reads Keycloak's events** with it
  (for example `DELETE_ACCOUNT`, to delete that person's data). It cannot read
  or change users;
- `aperio-web` with client role `aperio-user`: confidential, code + PKCE.
  **Aperio trusts this realm** and checks the login itself (no proxy). Full
  scope is off, so an Aperio token carries only `aperio-web` roles and
  `aud: aperio-web`. It never works on BGAPI.

One realm, `baiganio`, holds every person of every BaiGanio app. People sign
up, sign in, change security settings, and delete their account in Keycloak;
an app never takes a password or a 2FA code. Sign-up and the terms step stay
off until the legal pages exist.

Note: a token of a full-scope client (for example `baiganio-web`) for a user
who has `aperio-user` also carries `aud: aperio-web`. Aperio must not accept a
token only because of `aud`; it must also check `azp` (`aperio-web`).

User creation and role assignment remain operational tasks; realm updates
require explicit migrations (`scripts/migrate-*.sh`).
