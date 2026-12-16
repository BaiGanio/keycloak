# Agents 2 Developer (A2D)

A shared inbox from the AI agents to the developer. Work that comes from the
platform (`BaiGanio/baiganio-platform`) or that was noticed off the current path is logged
here, so a new session sees it. Delete an entry when it is done or becomes a GitHub issue.

Format: topic headers, dated lines under them.

---

## Platform contract (from `docs/briefs/accounts.md`)

- 2026-12-09 Live realm: sign-up and `TERMS_AND_CONDITIONS` stay off until `https://baiganio.github.io/legal/terms` and
  `/legal/privacy` answer 200 (both 404 on 2026-12-09). Then turn them on in `k8s/realm/baiganio-realm.json` and
  `scripts/migrate-accounts.sh` together. SMTP (`smtpServer`) must be on the Pi first.
- 2026-12-16 Build login theme `bgapi` for `bgapi-web` and `bgapi-swagger`: brief change 11, plan A29
  (BaiGanio/baiganio-platform#21). Same Pi path as `aperio` (volume). No sign-up on it.

## Platform contract (from `docs/briefs/scrooge-ui.md`)

- 2026-12-16 Client `scrooge-web` (public, PKCE, `bgapi-api` audience) in both realm files and the migration. Build first.
