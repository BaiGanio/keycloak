#!/usr/bin/env bash
# Bring a realm that already exists up to the accounts brief
# (docs/briefs/accounts.md, changes 1 to 7; change 10, the aperio theme, is not here).
#
# Why: realm import runs only when a realm is first made. The live "baiganio"
# realm on the Pi already exists, so the changes in k8s/realm/baiganio-realm.json
# do not reach it on their own. This script makes the live realm equal the file:
#   1. realm: verifyEmail = true, registrationEmailAsUsername = true
#   2. user profile: firstName and lastName optional
#   3. default-roles-<realm> gets account -> delete-account
#   4. required action delete_account on
#   5. clients bgapi-web, bgapi-events, aperio-web, with their mappers
#   6. client role aperio-web -> aperio-user (nobody gets it here)
#   7. service account of bgapi-events gets only realm-management -> view-events
#   8. realm themes: loginTheme, emailTheme, accountTheme = baiganio, on this
#      realm and on master (the admin console login). Only when Keycloak already
#      has the baiganio theme; aperio-web keeps aperio.
#
# It does NOT turn on sign-up (registrationAllowed) or TERMS_AND_CONDITIONS.
# Those wait for the legal pages (https://baiganio.github.io/legal/terms and
# /legal/privacy). It only prints their state.
#
# It is safe to run twice. It changes nothing that is already correct.
# It never sets a secret: Keycloak makes one. Read it in the admin console:
#   Clients -> bgapi-web / bgapi-events / aperio-web -> Credentials.
#
# Needs jq on the host.
#
# Usage, on the Pi (as the user who runs "sudo kubectl"):
#   ./scripts/migrate-accounts.sh
#
# Usage, against local Docker (from the repo root, "docker compose up -d"):
#   KC_TARGET=docker KC_ADMIN_PASSWORD=admin ./scripts/migrate-accounts.sh
#
# Settings (environment variables):
#   KC_TARGET          k3s (default) or docker
#   KC_REALM           realm to change (default: baiganio)
#   KC_ADMIN_USER      master-realm admin (default: admin)
#   KC_ADMIN_PASSWORD  admin password; if empty, kcadm asks for it (safer:
#                      the password is then not in the process list)
# The URIs below are the live values. They must equal the placeholder values
# in k8s/keycloak.yaml; change both or neither.
set -euo pipefail

TARGET="${KC_TARGET:-k3s}"
REALM="${KC_REALM:-baiganio}"
ADMIN_USER="${KC_ADMIN_USER:-admin}"
ADMIN_PASSWORD="${KC_ADMIN_PASSWORD:-}"

BGAPI_WEB_REDIRECT_URI="https://api.baiganio.io/signin-oidc"
BGAPI_WEB_POST_LOGOUT_URI="https://api.baiganio.io/signout-callback-oidc"
APERIO_REDIRECT_URI="https://aperio.live/auth/callback"
APERIO_POST_LOGOUT_URI="https://aperio.live/"

KCADM_CONFIG="/tmp/kcadm-migrate-accounts.config"

cd "$(dirname "$0")/.."

command -v jq >/dev/null || { echo "jq is missing. Install it first: sudo apt install jq" >&2; exit 2; }

kcadm() {
  case "$TARGET" in
    k3s)
      sudo kubectl --namespace keycloak exec -i deployment/keycloak -- \
        /opt/keycloak/bin/kcadm.sh "$@" --config "$KCADM_CONFIG" ;;
    docker)
      docker compose exec -T keycloak \
        /opt/keycloak/bin/kcadm.sh "$@" --config "$KCADM_CONFIG" ;;
    *)
      echo "KC_TARGET must be k3s or docker, not: $TARGET" >&2
      exit 2 ;;
  esac
}

# Print the id of the first match, or nothing.
first_id() {
  kcadm get "$@" --fields id --format csv --noquotes | head -n 1 | tr -d '\r'
}

if [ -n "$ADMIN_PASSWORD" ]; then
  kcadm config credentials --server http://localhost:8080 --realm master \
    --user "$ADMIN_USER" --password "$ADMIN_PASSWORD" >/dev/null
else
  # No password given: kcadm asks for it. It needs a terminal (-t) for that,
  # and the password stays out of the process list.
  case "$TARGET" in
    k3s)
      sudo kubectl --namespace keycloak exec -it deployment/keycloak -- \
        /opt/keycloak/bin/kcadm.sh config credentials --config "$KCADM_CONFIG" \
        --server http://localhost:8080 --realm master --user "$ADMIN_USER" ;;
    docker)
      docker compose exec keycloak \
        /opt/keycloak/bin/kcadm.sh config credentials --config "$KCADM_CONFIG" \
        --server http://localhost:8080 --realm master --user "$ADMIN_USER" ;;
  esac
fi
echo "Logged in as $ADMIN_USER. Realm: $REALM."

# --- 1. Realm settings -------------------------------------------------------
# Sign-up stays as it is. The password policy and brute-force settings stay.
# --no-merge: send only these two fields, so kcadm does not write empty
# defaults back into the realm.
kcadm update "realms/$REALM" --no-merge -s verifyEmail=true -s registrationEmailAsUsername=true
echo "Realm: verifyEmail=true, registrationEmailAsUsername=true."

# --- 2. User profile: first and last name optional ---------------------------
PROFILE="$(kcadm get users/profile -r "$REALM")"
NEW_PROFILE="$(printf '%s' "$PROFILE" |
  jq '(.attributes[] | select(.name == "firstName" or .name == "lastName")) |= del(.required)')"
if [ "$(printf '%s' "$PROFILE" | jq -S .)" = "$(printf '%s' "$NEW_PROFILE" | jq -S .)" ]; then
  echo "User profile: firstName and lastName are optional. No change."
else
  printf '%s' "$NEW_PROFILE" | kcadm update users/profile -r "$REALM" -f -
  echo "User profile: made firstName and lastName optional."
fi

# --- 3. Default roles get account -> delete-account --------------------------
DEFAULT_ROLE="default-roles-${REALM}"
ACCOUNT_ID="$(first_id clients -r "$REALM" -q clientId=account)"
if kcadm get "roles/$DEFAULT_ROLE/composites/clients/$ACCOUNT_ID" -r "$REALM" \
    --fields name --format csv --noquotes | tr -d '\r' | grep -qx delete-account; then
  echo "$DEFAULT_ROLE has account/delete-account. No change."
else
  kcadm add-roles -r "$REALM" --rname "$DEFAULT_ROLE" --cclientid account --rolename delete-account
  echo "Added account/delete-account to $DEFAULT_ROLE."
fi

# --- 4. Required action delete_account on ------------------------------------
kcadm update authentication/required-actions/delete_account -r "$REALM" -s enabled=true
echo "Required action delete_account: on."

# --- 5. Clients --------------------------------------------------------------
# Create the client, or make its settings right. Never touches the secret.
# Usage: upsert_client <clientId> <kcadm -s settings...>; prints the client uuid.
upsert_client() {
  local client="$1"; shift
  local id
  id="$(first_id clients -r "$REALM" -q clientId="$client" -q exact=true)"
  if [ -z "$id" ]; then
    kcadm create clients -r "$REALM" -s clientId="$client" "$@" >/dev/null 2>&1
    echo "Created client $client. Keycloak made its secret." >&2
  else
    kcadm update "clients/$id" -r "$REALM" "$@" >&2
    echo "Client $client exists. Settings checked." >&2
  fi
  first_id clients -r "$REALM" -q clientId="$client" -q exact=true
}

# Create the mapper, or make its settings right.
# Usage: upsert_mapper <client uuid> <client name> <mapper name> <kcadm -s settings...>
upsert_mapper() {
  local cid="$1" client="$2" name="$3"; shift 3
  local mid
  mid="$(kcadm get "clients/$cid/protocol-mappers/models" -r "$REALM" \
    --fields id,name --format csv --noquotes | tr -d '\r' |
    awk -F, -v n="$name" '$2 == n { print $1 }')"
  if [ -z "$mid" ]; then
    kcadm create "clients/$cid/protocol-mappers/models" -r "$REALM" -s "name=$name" "$@"
    echo "Created mapper '$name' on $client."
  else
    kcadm update "clients/$cid/protocol-mappers/models/$mid" -r "$REALM" "$@"
    echo "Mapper '$name' on $client exists. Settings checked."
  fi
}

CONFIDENTIAL=(
  -s enabled=true
  -s publicClient=false
  -s bearerOnly=false
  -s clientAuthenticatorType=client-secret
  -s implicitFlowEnabled=false
  -s directAccessGrantsEnabled=false
  -s protocol=openid-connect
)

# bgapi-web: BGAPI server pages, code flow with PKCE, no web origins.
BGAPI_WEB_ID="$(upsert_client bgapi-web "${CONFIDENTIAL[@]}" \
  -s 'name=BGAPI web pages' \
  -s 'description=BGAPI server pages: code flow with PKCE. Keycloak makes the secret; read it in the admin console.' \
  -s standardFlowEnabled=true \
  -s serviceAccountsEnabled=false \
  -s fullScopeAllowed=true \
  -s "redirectUris=[\"$BGAPI_WEB_REDIRECT_URI\"]" \
  -s 'webOrigins=[]' \
  -s 'attributes."pkce.code.challenge.method"=S256' \
  -s "attributes.\"post.logout.redirect.uris\"=$BGAPI_WEB_POST_LOGOUT_URI")"
# Single quotes: ${client_id} is for Keycloak, not for the shell.
# shellcheck disable=SC2016
upsert_mapper "$BGAPI_WEB_ID" bgapi-web "bgapi-api client roles" \
  -s protocol=openid-connect \
  -s protocolMapper=oidc-usermodel-client-role-mapper \
  -s 'config."usermodel.clientRoleMapping.clientId"=bgapi-api' \
  -s 'config."claim.name"=resource_access.${client_id}.roles' \
  -s 'config."jsonType.label"=String' \
  -s 'config.multivalued=true' \
  -s 'config."id.token.claim"=true' \
  -s 'config."access.token.claim"=false' \
  -s 'config."userinfo.token.claim"=false' \
  -s 'config."introspection.token.claim"=false'

# bgapi-events: client credentials only; BGAPI reads realm events.
BGAPI_EVENTS_ID="$(upsert_client bgapi-events "${CONFIDENTIAL[@]}" \
  -s 'name=BGAPI event reader' \
  -s 'description=Client credentials only. BGAPI reads realm events (DELETE_ACCOUNT). Its service account has only realm-management view-events. Keycloak makes the secret; read it in the admin console.' \
  -s standardFlowEnabled=false \
  -s serviceAccountsEnabled=true \
  -s fullScopeAllowed=true \
  -s 'attributes."post.logout.redirect.uris"=+')"

# aperio-web: Aperio login, code flow with PKCE. Full scope off: its tokens
# carry only aperio-web roles and aud aperio-web, never bgapi-api.
APERIO_ID="$(upsert_client aperio-web "${CONFIDENTIAL[@]}" \
  -s 'name=Aperio web' \
  -s 'description=Aperio login: code flow with PKCE. Full scope off: tokens carry only aperio-web roles and aud aperio-web. Keycloak makes the secret; read it in the admin console.' \
  -s standardFlowEnabled=true \
  -s serviceAccountsEnabled=false \
  -s fullScopeAllowed=false \
  -s "redirectUris=[\"$APERIO_REDIRECT_URI\"]" \
  -s 'webOrigins=[]' \
  -s 'attributes."pkce.code.challenge.method"=S256' \
  -s 'attributes.login_theme=aperio' \
  -s "attributes.\"post.logout.redirect.uris\"=$APERIO_POST_LOGOUT_URI")"
upsert_mapper "$APERIO_ID" aperio-web "aperio-web audience" \
  -s protocol=openid-connect \
  -s protocolMapper=oidc-audience-mapper \
  -s 'config."included.client.audience"=aperio-web' \
  -s 'config."access.token.claim"=true' \
  -s 'config."id.token.claim"=false' \
  -s 'config."userinfo.token.claim"=false' \
  -s 'config."introspection.token.claim"=true'

# --- 6. Client role aperio-user (the owner gives it by hand) -----------------
if kcadm get "clients/$APERIO_ID/roles/aperio-user" -r "$REALM" >/dev/null 2>&1; then
  echo "Role aperio-web/aperio-user exists. No change."
else
  kcadm create "clients/$APERIO_ID/roles" -r "$REALM" \
    -s name=aperio-user -s 'description=Use Aperio. The owner gives it by hand.'
  echo "Created role aperio-web/aperio-user."
fi

# --- 7. bgapi-events: same token as the JSON import --------------------------
# A client with a service account made through the admin API gets the
# "service_account" scope. The JSON import does not add it. Remove it.
SA_SCOPE_ID="$(kcadm get "clients/$BGAPI_EVENTS_ID/default-client-scopes" -r "$REALM" \
  --fields id,name --format csv --noquotes | tr -d '\r' |
  awk -F, '$2 == "service_account" { print $1 }')"
if [ -n "$SA_SCOPE_ID" ]; then
  kcadm delete "clients/$BGAPI_EVENTS_ID/default-client-scopes/$SA_SCOPE_ID" -r "$REALM"
  echo "Removed scope service_account from bgapi-events."
else
  echo "Scope service_account is not on bgapi-events. No change."
fi

SA_USER="service-account-bgapi-events"
SA_ID="$(first_id users -r "$REALM" -q username="$SA_USER" -q exact=true)"
if [ -z "$SA_ID" ]; then
  echo "Service account user $SA_USER is missing. Stop." >&2
  exit 1
fi
# add-roles does nothing if the role is already there.
kcadm add-roles -r "$REALM" --uusername "$SA_USER" \
  --cclientid realm-management --rolename view-events
echo "Service account $SA_USER has realm-management/view-events."

# A service account made through the admin API also gets the realm default
# roles. The JSON import does not give them. Remove them.
for ROLE in $(kcadm get "users/$SA_ID/role-mappings/realm" -r "$REALM" \
    --fields name --format csv --noquotes | tr -d '\r' | grep '^default-roles-' || true); do
  kcadm remove-roles -r "$REALM" --uusername "$SA_USER" --rolename "$ROLE"
  echo "Removed realm role $ROLE from $SA_USER."
done

SA_ROLES="$(kcadm get "users/$SA_ID/role-mappings" -r "$REALM" |
  jq -r '[(.realmMappings // [])[].name] + [(.clientMappings // {}) | to_entries[] | .key as $c | .value.mappings[] | "\($c)/\(.name)"] | sort | join(",")')"
echo "Service account roles: $SA_ROLES"
if [ "$SA_ROLES" != "realm-management/view-events" ]; then
  echo "WARNING: expected only realm-management/view-events. Remove the others by hand." >&2
fi

# --- 8. Realm themes: baiganio ----------------------------------------------
# Set them only when Keycloak has loaded the theme (Flux applied the volumes,
# or the Azure image has it). Otherwise the pages fall back or break.
SERVERINFO="$(kcadm get serverinfo)"
MISSING=""
for TYPE in login email account; do
  if ! printf '%s' "$SERVERINFO" | jq -e --arg t "$TYPE" '.themes[$t][]? | select(.name == "baiganio")' >/dev/null; then
    MISSING="$MISSING $TYPE"
  fi
done
if [ -n "$MISSING" ]; then
  echo "WARNING: Keycloak has no baiganio theme for:$MISSING. Realm themes not changed." >&2
else
  # master is not in a realm file, so only this step records its themes.
  for THEME_REALM in "$REALM" master; do
    THEMES="$(kcadm get "realms/$THEME_REALM" --fields loginTheme,emailTheme,accountTheme |
      jq -r '"\(.loginTheme // "")/\(.emailTheme // "")/\(.accountTheme // "")"')"
    if [ "$THEMES" = "baiganio/baiganio/baiganio" ]; then
      echo "Realm $THEME_REALM themes are baiganio. No change."
    else
      kcadm update "realms/$THEME_REALM" -s loginTheme=baiganio -s emailTheme=baiganio -s accountTheme=baiganio
      echo "Realm $THEME_REALM themes set to baiganio (was: $THEMES)."
    fi
  done
fi

# --- Report: what this script does not change --------------------------------
REALM_JSON="$(kcadm get "realms/$REALM")"
echo "Sign-up (registrationAllowed): $(printf '%s' "$REALM_JSON" | jq -r '.registrationAllowed'). Not changed here."
echo "TERMS_AND_CONDITIONS: $(kcadm get authentication/required-actions/TERMS_AND_CONDITIONS -r "$REALM" |
  jq -r '"enabled=\(.enabled) defaultAction=\(.defaultAction)"'). Not changed here."
if [ -z "$(printf '%s' "$REALM_JSON" | jq -r '.smtpServer.host // empty')" ]; then
  # Service accounts never log in through a browser: leave them out.
  UNVERIFIED="$(kcadm get users -r "$REALM" -q emailVerified=false --fields username --format csv --noquotes |
    tr -d '\r' | grep -v '^service-account-' | grep -c . || true)"
  echo "WARNING: realm $REALM has no SMTP server, so Keycloak cannot send the email check." >&2
  if [ "$UNVERIFIED" -gt 0 ]; then
    echo "WARNING: $UNVERIFIED user(s) have an unverified email. They cannot log in until mail works." >&2
  fi
fi

echo "Done. Read the new secrets in the admin console:"
echo "  Realm $REALM -> Clients -> bgapi-web, bgapi-events, aperio-web -> Credentials."
