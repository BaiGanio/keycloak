#!/usr/bin/env bash
# Turn on the BaiGanio login theme and self sign-up in LOCAL Docker only.
#
# Why a script and not the realm file: realm import runs only when a realm is
# first made, and k8s/realm/baiganio-realm.json is shared with k3s and Azure.
# The theme cannot go there yet: its picture has no licence (issue #16), and
# sign-up with email checks needs a real mail server (a credential, ask first).
#
# What it sets:
#   master, baiganio, baiganio-dev  loginTheme = baiganio
#   baiganio                        registrationAllowed = true
#                                   resetPasswordAllowed = true
#                                   registrationEmailAsUsername = true
#                                   firstName, lastName optional
#                                   eventsExpiration = 30 days
# Email checks (verifyEmail) stay off until a mail server exists: without one,
# a new user could never finish sign-up.
#
# Needs jq on the host. Safe to run twice. Usage, from the repo root, after "docker compose up -d":
#   ./scripts/dev-login-theme.sh
set -euo pipefail

ADMIN_USER="${KC_ADMIN_USER:-admin}"
ADMIN_PASSWORD="${KC_ADMIN_PASSWORD:-admin}"
KCADM=(docker compose exec -T keycloak /opt/keycloak/bin/kcadm.sh)
CONFIG=(--config /tmp/kcadm-dev-login-theme.config)

"${KCADM[@]}" config credentials "${CONFIG[@]}" --server http://localhost:8080 \
  --realm master --user "$ADMIN_USER" --password "$ADMIN_PASSWORD"

for realm in master baiganio baiganio-dev; do
  "${KCADM[@]}" update "realms/$realm" "${CONFIG[@]}" -s loginTheme=baiganio
  echo "$realm: loginTheme=baiganio"
done

"${KCADM[@]}" update realms/baiganio "${CONFIG[@]}" \
  -s registrationAllowed=true -s resetPasswordAllowed=true
echo "baiganio: registrationAllowed=true resetPasswordAllowed=true"

# Sign-up form: the email is the username (no Username field), names optional.
"${KCADM[@]}" update realms/baiganio "${CONFIG[@]}" -s registrationEmailAsUsername=true
"${KCADM[@]}" get realms/baiganio/users/profile "${CONFIG[@]}" \
  | jq '(.attributes[] | select(.name == "firstName" or .name == "lastName")) |= del(.required)' \
  | "${KCADM[@]}" update realms/baiganio/users/profile "${CONFIG[@]}" -f -
echo "baiganio: registrationEmailAsUsername=true, firstName/lastName optional"

# Login records (events): keep 30 days, not 180.
"${KCADM[@]}" update realms/baiganio "${CONFIG[@]}" -s eventsExpiration=2592000
echo "baiganio: eventsExpiration=30 days"
