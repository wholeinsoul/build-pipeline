# Changelog

All notable changes to the build pipeline framework.

## [2.1.0] — 2026-03-21

### Changed — Fix-and-Retry for Code Review + QA
- Code Review FAIL and QA FAIL no longer kill the pipeline immediately
- Both steps now retry up to 3 times: find failures → fix bugs in source → re-run
- Previous failure details are passed to the retry agent so it knows what to fix
- Only escalates to human (🆘) after all retries exhausted
- **Kill gates** (pipeline stops, no retry): CEO SKIP, Analysis NO-GO — these are idea-quality decisions, not fixable bugs
- **Retry gates** (fix and retry 3×): Code Review FAIL, QA FAIL — these are bugs, fix them

## [2.0.0] — 2026-03-21

### Changed — Verdict-Based Gates
- **Every step now requires an explicit verdict string**, not just file existence. A 100+ byte file with no verdict will NOT pass the gate.
- Required verdicts per step:
  - Step 2 CEO Review: `DECISION: BUILD/SKIP/PIVOT`
  - Step 3 Analysis: `VERDICT: GO/NO-GO`
  - Step 4 User Journey: `JOURNEY COMPLETE`
  - Step 5 Assumptions: `ASSUMPTIONS LOGGED`
  - Step 6 Test Plan: `TEST PLAN COMPLETE`
  - Step 7 Eng Review: `ARCHITECTURE APPROVED`
  - Step 9 Code Review: `REVIEW VERDICT: PASS/FAIL` + `REVIEW SUMMARY: X critical, Y warnings, Z info`
  - Step 10 QA: `QA VERDICT: PASS/PASS WITH ISSUES/FAIL`
  - Step 11 Deploy: `DEPLOY STATUS: LIVE/FAILED`

### Added — Kill Gates
- 4 pipeline kill points: CEO SKIP, Analysis NO-GO, Code Review FAIL, QA FAIL
- Pipeline stops and commits whatever artifacts exist to GitHub

### Added — Competitor Kill-Switch (CEO Review)
- If an identical product exists at a similar price with no differentiation gap → automatic SKIP
- High IdeaBrowser scores (≥8) with >3 funded competitors = almost certainly SKIP
- Scores measure MARKET size, not our POSITION in it

### Removed — Streak Bias
- CEO review no longer considers how long since the last BUILD
- "Breaks X-day SKIP streak" is not a valid reason to build
- 10 SKIPs in a row is fine if none pass the bar

### Fixed — Missing Pipeline Steps
- Old script (v1) had 10 steps, DAILY-PROCESS.md defined 13
- Script was missing: User Journey (Step 4), Riskiest Assumptions (Step 5), Test Plan (Step 6)
- File numbering was wrong (script had 05=eng-review, process had 05=user-journey)
- Now fully aligned: 13 steps, correct numbering

## [1.0.0] — 2026-03-13

### Added
- Initial 13-step pipeline in DAILY-PROCESS.md
- Initial orchestrator script (daily-build.sh) with 10 steps and file-existence gates
- Ralph Loop (2x) on high-judgment steps (2, 4, 7, 9)
- Production Mode with ECC commands
- Amazon LP integration per step
