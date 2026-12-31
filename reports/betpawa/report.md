# BetPawa Ghana: odds and payout transparency. Partial investigation report

Status: **PARTIAL. Most phases are blocked.** Read this before anything else.
Prepared: 2026-12-31 (UTC). Scope: public pages only. No login, no bets, no payments.
Privacy: no session tokens, cookies, or personal identifiers were collected or are reproduced here.

## Executive summary

We could not produce the evidence this investigation was designed around. The full browser capture never ran. Its GitHub Actions jobs were refused before starting, with the reason "recent account payments have failed or your spending limit needs to be increased". That is a billing block on the repository's account, and resolving it needs the account owner. Without the capture, the fallback routes gave us page text but no displayed prices.

What we do have is limited. The Ghana site shows market names and promotional terms, but the text we could retrieve does not include the price numbers. So we cannot compare what the site's API returns with what it displays, we cannot compute implied probabilities, and we cannot measure a house margin. We also cannot say how payouts are calculated, whether odds moved during the observation, or which third parties receive data.

The one substantive finding is a conflict about the Win Bonus cap. The Ghana homepage advertises a "1250% Win Bonus". A third-party review dated July 2026 says the cap for Ghana is 500%. We could not verify either claim against BetPawa's terms.

Nothing in this report supports a conclusion about odds manipulation.

## Evidence index

| Evidence ID | What it is | Retrieved (UTC) | Method | Status | SHA-256 |
| --- | --- | --- | --- | --- | --- |
| EV-P-001 | betpawa.com.gh homepage excerpts | 2026-12-31 ~18:41 | fetch_page (rendered text) | PARTIAL, no prices | `493e3f0f…d920` |
| EV-P-002 | Event page, Millwall vs Wolverhampton (kick-off 12:30 Fri 01/01) | 2026-12-31 ~18:42 | fetch_page | PARTIAL, no prices | `d46fc22d…b357` |
| EV-P-003 | Third-party review of the Ghana Win Bonus | 2026-12-31 ~18:43 | web search snippet | third-party claim | `ab65b649…9249` |
| EV-CAP-001 | Failed browser capture, run 53018602087 (and 53016338781, 53016461624) | 2026-12-31 18:23–18:40 | GitHub Actions | BLOCKED, billing | n/a |

Hashes are of the saved excerpt files in `reports/betpawa/evidence/`. The full list is in `evidence/SHA256SUMS.txt`. The excerpts are verbatim copies of tool output, not raw HTML. Domain note: the requested host `betpawa.gh` has no DNS record for either the sandbox or the fetch tool, so all page evidence comes from `betpawa.com.gh`, which the search results identify as the Ghana site.

## Findings by phase

### Phase 1: Odds transparency (API values vs displayed values). PARTIAL / NOT ANSWERED

- **Not answered.** The API response is not captured, and the displayed prices are not in the retrieved text. So no comparison is possible, including whether displayed numbers are rounded or truncated.
- What we can state: the event page and homepage show market names and selection labels ("1X2 | Full Time", "1 / X / 2", "Over 2.5", "1X", "Yes/No") with no numbers beside them (EV-P-001, EV-P-002).
- Limitation: the fetch tool's text converter may remove numbers rendered in price elements. That would explain the missing prices, but we cannot confirm it from here.

### Phase 2: Where the numbers are born; implied probability and margin. BLOCKED

- Whether odds are delivered pre-fetched or computed in the browser: **not determined**. The bundle that would show this was never retrieved.
- Implied probability sums and house margin: **not computed**. No displayed odds were available to compute them from. See the table below.
- The event page shows a "Win Probability" block with percentages (EV-P-002). We do not state which percentage belongs to which outcome, because the text sequence is ambiguous. We do not sum these figures, since they are not odds and the mapping is unknown.

**Margin table (Phase 2). Intentionally empty.**

| Market | Selections | Displayed odds | Sum of 1/odds | Margin (%) | Evidence |
| --- | --- | --- | --- | --- | --- |
| 1X2 full time (Millwall vs Wolverhampton) | 1 / X / 2 | not captured | not computed | not computed | EV-P-002 |
| Over/Under 2.5 | Over / Under | not captured | not computed | not computed | EV-P-001 |
| Both Teams To Score | Yes / No | not captured | not computed | not computed | EV-P-001 |
| Double chance | 1X / 12 / X2 | not captured | not computed | not computed | EV-P-002 |
| Any further market | n/a | not captured | not computed | not computed | n/a |

The margin formula is sum(1/odds) minus 1 across the selections of one market. It is listed so the table can be filled in once prices exist. The table is not filled in with numbers, because none were captured.

### Phase 3: Bet slip and payout math. PARTIAL

- Not determined: what is sent when picks are added, and whether "potential win" and bonuses are computed in the browser or fetched from the server. No bundle was retrieved, and the bet slip was not operated, which is correct under the no-bets rule.
- Promotional terms as displayed: "1250% Win Bonus" and "50% Casino Cashback" appear on the Ghana homepage (EV-P-001).
- Conflict: a third-party review (EV-P-003) says the Ghana Win Bonus is "capped at 500%" and that higher caps apply in other markets. Our retrieved text does not show the cap or the bonus formula. We report the conflict and do not resolve it.

### Phase 4: Third-party data collection. NOT COMPLETED

- The request-level data flows were not captured. The HAR was never produced, so we cannot name any tracker, ad, or analytics endpoint or what it receives.
- The only domain evidence is that the page's links and images in the retrieved text point to `betpawa.com.gh`. That says nothing about requests made by scripts.

### Phase 5: Odds movement during observation. NOT COMPLETED

- No time series of prices was obtained, so no odds movement can be quantified.
- The planned repeat fetches were not run. Their output would have had no prices to compare, so we did not generate extra text.

## What this evidence CANNOT show

- **Server-side odds computation is out of reach.** Even a complete browser capture would show only what the browser received. How BetPawa's servers set prices, and what inputs they use, cannot be seen from outside.
- **No conclusion about intentional manipulation is possible** from this data. No prices were captured, so there is nothing to test for manipulation. Even complete data could not show intent.
- **No margin figures exist** in this report, because no displayed odds were captured.
- **Nothing about payouts is verified.** The bonus cap conflict is unresolved, and no bet-slip calculation was observed.
- **Nothing about data sharing is established**, because no request-level capture exists.
- **Domain substitution.** All page evidence is from `betpawa.com.gh`, not the requested `betpawa.gh`. The `.gh` host did not resolve from either tool.
- **The fetch tool's text is not the page.** It is converted text. Missing numbers may be a conversion artifact, not a site property. That is unverified.

## Path to completion

A complete run needs one of these:

1. **Account billing fixed** for the repository (Settings > Billing & plans). Then the existing `web-capture-lab` workflow can run. It captures the HAR, websocket frames, and snapshots, with redaction and SHA-256 manifests, and commits to the `captures` branch. That would complete Phases 1, 2, 4, and 5 and upgrade the Phase 3 findings.
2. **A browser export from the user's own machine.** A HAR with cookies removed, plus the page HTML and scripts, each with a SHA-256 hash. This would give the same coverage for a single session, and the analysis would be run on those files.

Either one upgrades the PARTIAL items. Nothing in this report needs to be redone.

## Decisions

See `reports/betpawa/decision-log.md` (D-01 to D-11).
