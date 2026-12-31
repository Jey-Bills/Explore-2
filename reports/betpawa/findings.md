# BetPawa (Ghana) odds and payout transparency: running findings

Scope: public pages only. No login, no bets. Session tokens, cookies, and personal identifiers are redacted and never copied here.

## Step 0: evidence pipeline (checkpoint)

- Built `.github/workflows/web-capture-lab.yml` (workflow_dispatch) and `tools/web-capture/` (Playwright capture, curl fallback, sanitizer).
- Sandbox cannot reach `www.betpawa.gh` (HTTP 000). The capture therefore must run on a GitHub runner.
- Local checks: sanitizer test on a synthetic HAR (no secret strings left in output); curl fallback against a local page.
- Status: pipeline committed. The real capture has not run yet.
