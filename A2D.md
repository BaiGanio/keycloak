# Agents 2 Developer (A2D)

A shared inbox from the AI agents to the developer. Work that comes from the
platform (`BaiGanio/baiganio-platform`) or that was noticed off the current path is logged
here, so a new session sees it. Delete an entry when it is done or becomes a GitHub issue.

Format: topic headers, dated lines under them.

---

## Platform contract (from `docs/briefs/accounts.md`)

- 2026-12-09 Login theme `aperio` for `aperio-web` only (brief change 10, BaiGanio/baiganio-platform#17). Decided
  2026-12-09: themes reach the Pi as a volume (kustomize `configMapGenerator`, one ConfigMap per theme, mounted at
  `/opt/keycloak/themes/<name>`); Azure gets `COPY themes/` in `azure/Dockerfile`. Write it in `K3SPI5.md`. Set
  `login_theme` on the live realm only after the theme is there.
- 2026-12-09 Live realm: sign-up and `TERMS_AND_CONDITIONS` stay off until `https://baiganio.github.io/legal/terms` and
  `/legal/privacy` answer 200 (both 404 on 2026-12-09). Then turn them on in `k8s/realm/baiganio-realm.json` and
  `scripts/migrate-accounts.sh` together. SMTP (`smtpServer`) must be on the Pi first.
