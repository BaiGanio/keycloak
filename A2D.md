# Agents 2 Developer (A2D)

A shared inbox from the AI agents to the developer. Work that comes from the
platform (`BaiGanio/baiganio-platform`) or that was noticed off the current path is logged
here, so a new session sees it. Delete an entry when it is done or becomes a GitHub issue.

Format: topic headers, dated lines under them.

---

## Platform contract (from `docs/briefs/accounts.md`)

- 2026-12-08 Build the brief: sign-up on, `default-roles-baiganio` (+ `delete-account`, no `bgapi-api` role),
  `delete_account` on, clients `bgapi-web`, `bgapi-events`, `aperio-web` + role `aperio-user`, in both realm files.
  Plan A1-A23 (BaiGanio/baiganio-platform#10, #11, #12, #13, #14, #15).
- 2026-12-09 `aperio-web` changed: redirect `/auth/callback` (dev port 3000), post-logout URI, PKCE `S256`. New login theme
  `themes/aperio` for `aperio-web` only; footer keeps terms and privacy links. Pick how themes reach the Pi. Brief changes 6, 10
  (BaiGanio/baiganio-platform#16, #17).
- 2026-12-08 `scripts/migrate-accounts.sh` for the live realm, safe to run twice. Do not turn on sign-up on the Pi
  before the legal pages exist (`https://baiganio.github.io/legal/terms`, `/legal/privacy`).
- 2026-12-08 `trash/plans/gdpr-signup.md`: Q4 now says the legal pages live in repo `BaiGanio/legal`; step 6 uses `bgapi-events`.
