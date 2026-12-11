# Agents 2 Developer (A2D)

A shared inbox from the AI agents to the developer. Work that comes from the
platform (`BaiGanio/baiganio-platform`) or that was noticed off the current path is logged
here, so a new session sees it. Delete an entry when it is done or becomes a GitHub issue.

Format: topic headers, dated lines under them.

---

## Platform contract (from `docs/briefs/accounts.md`)

- 2026-12-11 The `baiganio` themes (`themes/baiganio/`) are still not on the Pi or in the Azure image.
- 2026-12-09 Live realm: sign-up and `TERMS_AND_CONDITIONS` stay off until `https://baiganio.github.io/legal/terms` and
  `/legal/privacy` answer 200 (both 404 on 2026-12-09). Then turn them on in `k8s/realm/baiganio-realm.json` and
  `scripts/migrate-accounts.sh` together. SMTP (`smtpServer`) must be on the Pi first.
