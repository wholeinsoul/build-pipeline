#!/bin/bash
# =============================================================================
# Vishwakarma Daily Build Pipeline — Orchestrator (v2.1)
# =============================================================================
# 13 steps matching DAILY-PROCESS.md exactly.
# Gates check CONTENT (explicit verdicts), not just file existence.
# No streak bias. No building for the sake of building.
# Code Review + QA failures trigger fix-and-retry (up to MAX_RETRIES).
# Only escalates to human when retries are exhausted.
# =============================================================================

set -euo pipefail

WORKSPACE="/Users/nk/.openclaw/workspace-vishwakarma"
DATE=$(date +%Y-%m-%d)
TOPIC_ID="4111"
TELEGRAM_TARGET="-1003704913169:topic:${TOPIC_ID}"

PROJECT_DIR=""
SLUG=""
MAX_RETRIES=3

log() {
  echo "[$(date '+%H:%M:%S')] $1"
}

push_to_github() {
  local commit_msg="${1:-🏗️ ${DATE}: ${SLUG} — daily build}"
  if [ -z "$PROJECT_DIR" ] || [ ! -d "$PROJECT_DIR" ]; then
    log "⚠️ No project directory to push"
    return 0
  fi

  log "📤 Pushing to GitHub..."
  cd "${WORKSPACE}"

  REPO_DIR="${WORKSPACE}/vishwakarma-builds"
  if [ ! -d "$REPO_DIR" ]; then
    gh repo clone wholeinsoul/vishwakarma-builds "$REPO_DIR" 2>/dev/null || \
      git clone https://github.com/wholeinsoul/vishwakarma-builds.git "$REPO_DIR" 2>/dev/null || \
      { mkdir -p "$REPO_DIR" && cd "$REPO_DIR" && git init && gh repo create wholeinsoul/vishwakarma-builds --public --source=. 2>/dev/null; }
  fi

  DEST="${REPO_DIR}/projects/${DATE}-${SLUG}"
  mkdir -p "$DEST"
  rsync -av --exclude='node_modules' --exclude='.next' --exclude='.git' --exclude='tmp' \
    "${PROJECT_DIR}/" "$DEST/"

  cd "$REPO_DIR"
  git add -A
  git commit -m "$commit_msg" 2>/dev/null || log "⚠️ Nothing to commit"
  git push origin main 2>/dev/null || git push origin master 2>/dev/null || log "⚠️ Push failed"
  log "✅ Pushed to GitHub"
}

fail() {
  log "❌ PIPELINE FAILED at Step $1: $2"
  push_to_github "❌ ${DATE}: ${SLUG} — pipeline failed at step $1"
  openclaw system event --text "❌ Daily build pipeline FAILED at Step $1: $2. Artifacts committed to GitHub." --mode now 2>/dev/null || true
  exit 1
}

# Gate: file exists and has minimum size
check_file() {
  local file="$1"
  local step="$2"
  if [ ! -f "$file" ]; then
    fail "$step" "Required file missing: $file"
  fi
  local size=$(wc -c < "$file" | tr -d ' ')
  if [ "$size" -lt 100 ]; then
    fail "$step" "File too small (${size} bytes), likely incomplete: $file"
  fi
  log "✅ File gate: $(basename $file) (${size} bytes)"
}

# Gate: file contains a required verdict/keyword (case-insensitive)
check_verdict() {
  local file="$1"
  local pattern="$2"
  local step="$3"
  local description="$4"
  if ! grep -qi "$pattern" "$file"; then
    fail "$step" "Missing required verdict in $(basename $file): expected pattern matching '${pattern}'. ${description}"
  fi
  local match=$(grep -i "$pattern" "$file" | head -1 | sed 's/^[[:space:]]*//')
  log "✅ Verdict gate: ${match}"
}

# Gate: file must NOT contain a kill pattern
check_no_kill() {
  local file="$1"
  local pattern="$2"
  local step="$3"
  local description="$4"
  if grep -qi "$pattern" "$file"; then
    local match=$(grep -i "$pattern" "$file" | head -1 | sed 's/^[[:space:]]*//')
    log "🛑 Kill signal found: ${match}"
    push_to_github "⏭️ ${DATE}: ${SLUG} — ${description}"
    openclaw system event --text "⏭️ Daily build: ${description}. Research committed to GitHub." --mode now 2>/dev/null || true
    exit 0
  fi
}

# =============================================================================
# STEP 1: SCRAPE
# =============================================================================
step1_scrape() {
  log "📥 Step 1: SCRAPE — Archiving IdeaBrowser idea..."

  openclaw agent --agent vishwakarma --timeout 300 --message "
STEP 1 ONLY — SCRAPE

Read TOOLS.md for browser profile info.
Open https://www.ideabrowser.com/idea-of-the-day in your vishwakarma browser profile.
Archive ALL idea data to: projects/${DATE}-<slug>/docs/01_idea-data.md
Replace <slug> with a short kebab-case name from the idea title.

Capture EVERYTHING: problem description, solution, MVP strategy, revenue model, growth strategy, scores, business fit, keywords, community signals, value ladder, why now details, execution plan, citations, competitor landscape.

When done, write the project slug (just the slug) to: ${WORKSPACE}/tmp/today-slug.txt
Close browser tabs when done.
" 2>&1 || fail "1" "Scrape sub-agent failed"

  if [ -f "${WORKSPACE}/tmp/today-slug.txt" ]; then
    SLUG=$(cat "${WORKSPACE}/tmp/today-slug.txt" | tr -d '[:space:]')
    PROJECT_DIR="${WORKSPACE}/projects/${DATE}-${SLUG}"
  else
    PROJECT_DIR=$(find "${WORKSPACE}/projects" -maxdepth 1 -name "${DATE}-*" -type d | head -1)
    if [ -z "$PROJECT_DIR" ]; then
      fail "1" "No project directory created and no slug file found"
    fi
    SLUG=$(basename "$PROJECT_DIR" | sed "s/${DATE}-//")
  fi

  log "📁 Project: ${PROJECT_DIR}"
  check_file "${PROJECT_DIR}/docs/01_idea-data.md" "1"
}

# =============================================================================
# STEP 2: CEO REVIEW
# =============================================================================
step2_ceo_review() {
  log "🎯 Step 2: CEO REVIEW..."
  check_file "${PROJECT_DIR}/docs/01_idea-data.md" "2 (gate)"

  openclaw agent --agent vishwakarma --timeout 600 --message "
STEP 2 ONLY — CEO REVIEW (3x Ralph Loop — do 3 passes)

QUALITY: 3x RALPH LOOP (mandatory):
- Pass 1: Do the full CEO review
- Pass 2: Challenge your own review — what did you miss? What's the strongest argument against your decision? Fix it.
- Pass 3: Final review — would you bet the whole night on this being right? Last chance to flip BUILD↔SKIP.

Read these files:
- skills/gstack/plan-ceo-review/SKILL.md (the framework)
- ${PROJECT_DIR}/docs/01_idea-data.md (today's idea)
- research/problems-log.md (past decisions — for context, NOT for streak pressure)

Run the CEO review framework on this idea.

CRITICAL RULES — READ BEFORE YOU START:
1. Do NOT factor in how long it has been since the last BUILD. Whether we built yesterday or haven't built in 30 days is IRRELEVANT. A SKIP is the correct decision when the idea doesn't pass the bar. 10 SKIPs in a row is fine.
2. COMPETITOR KILL-SWITCH: If an identical or near-identical product already exists at a similar price point with similar features AND there is no clear differentiation gap we can exploit overnight, the idea is an AUTOMATIC SKIP. Not 'validated category' — SKIP.
3. High IdeaBrowser scores mean big MARKET, not good POSITION for us. Score ≥8 with >3 funded competitors in the exact feature space = almost certainly SKIP.

Framework:
- WHO specifically has this problem? Persona, JTBD, current workarounds.
- Premise Challenge: Is this the right problem? Alternative framings?
- What's the actual user outcome? Most direct path?
- What would happen if we did nothing?
- Dream State Mapping: Current → This Plan → 12-month ideal
- 10x check: 10x more ambitious for 2x effort?
- Existing solutions: Search for EXACT competitors. Not adjacent tools — products that do THE SAME THING at THE SAME PRICE for THE SAME USER.
- Competitive window: Is there a gap we can exploit? What can we build overnight that they DON'T have?

End with EXACTLY this format (must appear in the file):
DECISION: BUILD
or
DECISION: SKIP
or
DECISION: PIVOT

If SKIP, explain why in 2-3 sentences.
If BUILD, explain the specific differentiation gap that justifies building.

Write everything to: ${PROJECT_DIR}/docs/02_ceo-review.md
" 2>&1 || fail "2" "CEO review sub-agent failed"

  check_file "${PROJECT_DIR}/docs/02_ceo-review.md" "2"

  # Verdict gate: must contain an explicit DECISION line
  check_verdict "${PROJECT_DIR}/docs/02_ceo-review.md" "DECISION:" "2" "CEO review must contain 'DECISION: BUILD/SKIP/PIVOT'"

  # Kill gate: SKIP = clean exit
  if grep -qi "DECISION:.*SKIP" "${PROJECT_DIR}/docs/02_ceo-review.md"; then
    log "⏭️ CEO Review: SKIP"
    push_to_github "⏭️ ${DATE}: ${SLUG} — CEO SKIP"
    openclaw system event --text "⏭️ Daily build: CEO Review SKIP. See docs/02_ceo-review.md for reasoning." --mode now 2>/dev/null || true
    exit 0
  fi
}

# =============================================================================
# STEP 3: ANALYSIS + PITCH
# =============================================================================
step3_analysis() {
  log "📊 Step 3: ANALYSIS + PITCH..."
  check_file "${PROJECT_DIR}/docs/02_ceo-review.md" "3 (gate)"

  openclaw agent --agent vishwakarma --timeout 300 --message "
STEP 3 ONLY — ANALYSIS + PITCH

Read these files:
- skills/business-idea-research/SKILL.md (the framework)
- ${PROJECT_DIR}/docs/01_idea-data.md
- ${PROJECT_DIR}/docs/02_ceo-review.md

Write TWO files:

1. ${PROJECT_DIR}/docs/03_analysis.md — Critical analysis:
   - What works (with evidence)
   - What doesn't work / pitfalls (be honest)
   - Market sizing: TAM / SAM / SOM
   - Competitive landscape matrix
   - Scores (1-10): Market Size, Timing, Feasibility, Revenue Potential, MVP Fit
   - Overall GO/NO-GO verdict with reasoning
   End with EXACTLY: VERDICT: GO or VERDICT: NO-GO

2. ${PROJECT_DIR}/docs/04_pitch-60s.md — 60-second pitch:
   - Hook (5 sec), Problem (10 sec), Solution (15 sec), Traction (10 sec), Market (5 sec), Team (5 sec), Ask (10 sec)
" 2>&1 || fail "3" "Analysis sub-agent failed"

  check_file "${PROJECT_DIR}/docs/03_analysis.md" "3"
  check_file "${PROJECT_DIR}/docs/04_pitch-60s.md" "3"
  check_verdict "${PROJECT_DIR}/docs/03_analysis.md" "VERDICT:" "3" "Analysis must contain 'VERDICT: GO/NO-GO'"

  # NO-GO from analysis = stop
  if grep -qi "VERDICT:.*NO-GO" "${PROJECT_DIR}/docs/03_analysis.md"; then
    log "⏭️ Analysis: NO-GO"
    push_to_github "⏭️ ${DATE}: ${SLUG} — Analysis NO-GO"
    openclaw system event --text "⏭️ Daily build: Analysis verdict NO-GO. See docs/03_analysis.md." --mode now 2>/dev/null || true
    exit 0
  fi
}

# =============================================================================
# STEP 4: USER JOURNEY
# =============================================================================
step4_user_journey() {
  log "🧭 Step 4: USER JOURNEY..."
  check_file "${PROJECT_DIR}/docs/03_analysis.md" "4 (gate)"

  openclaw agent --agent vishwakarma --timeout 600 --message "
STEP 4 ONLY — USER JOURNEY (3x Ralph Loop — do 3 passes)

QUALITY: 3x RALPH LOOP (mandatory):
- Pass 1: Write the full user journey — PRFAQ, personas, flows
- Pass 2: Walk through each flow as the user. Does every step make sense? Are there gaps where the user would be confused or stuck? Fix it.
- Pass 3: Final review — could a developer build this from your flows alone with zero ambiguity? If any step is vague, make it concrete.

Read these files:
- ${PROJECT_DIR}/docs/01_idea-data.md
- ${PROJECT_DIR}/docs/02_ceo-review.md
- ${PROJECT_DIR}/docs/03_analysis.md

Write ${PROJECT_DIR}/docs/05_user-journey.md with:

1. PRFAQ (Working Backwards):
   - Press Release (1 paragraph): what, who, problem, benefit, customer quote
   - FAQ — Customer: How does it work? Cost? Objections? Different from competitor?
   - FAQ — Internal: Success metrics? Biggest risks? Simplest MVP? V2?

2. Personas:
   - Primary users (named, with context)
   - Anti-personas (who is this NOT for)

3. User Flows (step-by-step):
   - Entry point → Onboarding → Core flow (happy path) → Error paths → Edge cases
   - For each step: what user sees, what user does, what system does, emotional state

End with EXACTLY: JOURNEY COMPLETE

This file defines WHAT we are building. If the flows don't make sense, the build will fail.
" 2>&1 || fail "4" "User journey sub-agent failed"

  check_file "${PROJECT_DIR}/docs/05_user-journey.md" "4"
  check_verdict "${PROJECT_DIR}/docs/05_user-journey.md" "JOURNEY COMPLETE" "4" "User journey must end with 'JOURNEY COMPLETE'"
}

# =============================================================================
# STEP 5: RISKIEST ASSUMPTIONS
# =============================================================================
step5_assumptions() {
  log "🎲 Step 5: RISKIEST ASSUMPTIONS..."
  check_file "${PROJECT_DIR}/docs/05_user-journey.md" "5 (gate)"

  openclaw agent --agent vishwakarma --timeout 300 --message "
STEP 5 ONLY — RISKIEST ASSUMPTIONS

Read these files:
- ${PROJECT_DIR}/docs/02_ceo-review.md
- ${PROJECT_DIR}/docs/05_user-journey.md

Write ${PROJECT_DIR}/docs/06_assumptions.md with:

1. List every assumption the product depends on (technical, market, user behavior)
2. Classify each:
   - Impact if wrong: 🔴 Kills product | 🟡 Degrades it | 🟢 Minor
   - Certainty: ✅ Proven | ⚠️ Believed | ❌ Hope (untested)
3. Rank by risk: 🔴+❌ = existential
4. Top 3-5 riskiest: validation plan for each
   - Cheapest/fastest experiment to test
   - What result would make us STOP or PIVOT?

For nightly MVPs, keep it lightweight — 3-5 assumptions, quick validation notes.

End with EXACTLY: ASSUMPTIONS LOGGED
" 2>&1 || fail "5" "Assumptions sub-agent failed"

  check_file "${PROJECT_DIR}/docs/06_assumptions.md" "5"
  check_verdict "${PROJECT_DIR}/docs/06_assumptions.md" "ASSUMPTIONS LOGGED" "5" "Assumptions file must end with 'ASSUMPTIONS LOGGED'"
}

# =============================================================================
# STEP 6: TEST PLAN
# =============================================================================
step6_test_plan() {
  log "✅ Step 6: TEST PLAN..."
  check_file "${PROJECT_DIR}/docs/05_user-journey.md" "6 (gate)"
  check_file "${PROJECT_DIR}/docs/06_assumptions.md" "6 (gate)"

  openclaw agent --agent vishwakarma --timeout 300 --message "
STEP 6 ONLY — TEST PLAN (derived from user journey + assumptions, NOT architecture)

Read these files:
- ${PROJECT_DIR}/docs/05_user-journey.md (user flows to verify)
- ${PROJECT_DIR}/docs/06_assumptions.md (risks to validate)

Write ${PROJECT_DIR}/docs/07_test-plan.md with:

For each user flow from Step 4:
- Happy path → expected outcome
- Error path → expected error handling
- Edge cases → expected behavior

Include:
- Test Matrix (table): User Flow × Scenario × Expected Result × Priority (P0/P1/P2)
- Performance targets (from user's perspective)
- Security tests (what shouldn't be possible)

These are ACCEPTANCE CRITERIA. They define 'done.' Eng review may add unit/integration tests later.

End with EXACTLY: TEST PLAN COMPLETE
" 2>&1 || fail "6" "Test plan sub-agent failed"

  check_file "${PROJECT_DIR}/docs/07_test-plan.md" "6"
  check_verdict "${PROJECT_DIR}/docs/07_test-plan.md" "TEST PLAN COMPLETE" "6" "Test plan must end with 'TEST PLAN COMPLETE'"
}

# =============================================================================
# STEP 7: ENG REVIEW
# =============================================================================
step7_eng_review() {
  log "🏗️ Step 7: ENG REVIEW..."
  check_file "${PROJECT_DIR}/docs/07_test-plan.md" "7 (gate)"

  openclaw agent --agent vishwakarma --timeout 600 --message "
STEP 7 ONLY — ENG REVIEW (3x Ralph Loop — do 3 passes)

QUALITY: 3x RALPH LOOP (mandatory):
- Pass 1: Write the full architecture — schema, APIs, data flow, deployment
- Pass 2: Trace every user flow from 05_user-journey.md through the architecture. Does the data flow work? Are there missing endpoints, tables, or error handlers? Fix it.
- Pass 3: Final review — could a developer build this in one night from your spec alone? Find the three weakest points and strengthen them.

Read these files:
- skills/gstack/plan-eng-review/SKILL.md (the framework)
- ${PROJECT_DIR}/docs/01_idea-data.md
- ${PROJECT_DIR}/docs/02_ceo-review.md
- ${PROJECT_DIR}/docs/05_user-journey.md
- ${PROJECT_DIR}/docs/07_test-plan.md

Write TWO files:

1. ${PROJECT_DIR}/docs/08_eng-review.md:
   - Tech stack decision with rationale
   - ASCII architecture diagram
   - Database schema (tables, relationships, indexes)
   - API endpoints / pages
   - Data flow with shadow paths (nil, empty, error)
   - Failure modes mapped
   - Edge cases identified
   - Security considerations
   - Deployment plan
   - Implementation-specific tests (unit, integration) to supplement acceptance tests
   End with EXACTLY: ARCHITECTURE APPROVED

2. ${PROJECT_DIR}/docs/09_architecture.html:
   - Self-contained HTML with Mermaid.js (CDN)
   - System architecture, data flow, component hierarchy, database ERD
" 2>&1 || fail "7" "Eng review sub-agent failed"

  check_file "${PROJECT_DIR}/docs/08_eng-review.md" "7"
  check_file "${PROJECT_DIR}/docs/09_architecture.html" "7"
  check_verdict "${PROJECT_DIR}/docs/08_eng-review.md" "ARCHITECTURE APPROVED" "7" "Eng review must end with 'ARCHITECTURE APPROVED'"
}

# =============================================================================
# STEP 8: BUILD
# =============================================================================
step8_build() {
  log "🔨 Step 8: BUILD..."
  check_file "${PROJECT_DIR}/docs/08_eng-review.md" "8 (gate)"

  mkdir -p "${PROJECT_DIR}/src"

  openclaw agent --agent vishwakarma --timeout 1800 --message "
STEP 8 ONLY — BUILD

Read these files:
- ${PROJECT_DIR}/docs/08_eng-review.md (architecture spec)
- ${PROJECT_DIR}/docs/05_user-journey.md (what user flows must work)
- ${PROJECT_DIR}/docs/07_test-plan.md (acceptance criteria)

Build the MVP in ${PROJECT_DIR}/src/ following the eng-review spec exactly.

Requirements:
- Must be FUNCTIONAL (not a mockup)
- Must include README.md with setup + run instructions
- Must include schema/seed files if applicable
- Must include .env.example if env vars needed
- npm run build MUST succeed with zero errors
- Write test files per the test plan

When build is complete and verified working, write 'BUILD COMPLETE' to ${PROJECT_DIR}/tmp/build-status.txt
" 2>&1 || fail "8" "Build sub-agent failed"

  # Gate: enough files produced
  local file_count=$(find "${PROJECT_DIR}/src" -type f -not -path '*/node_modules/*' -not -path '*/.git/*' -not -path '*/.next/*' | wc -l | tr -d ' ')
  if [ "$file_count" -lt 5 ]; then
    fail "8" "Build produced only ${file_count} files — likely incomplete"
  fi

  # Gate: build status marker
  if [ -f "${PROJECT_DIR}/tmp/build-status.txt" ]; then
    if grep -qi "BUILD COMPLETE" "${PROJECT_DIR}/tmp/build-status.txt"; then
      log "✅ Build: ${file_count} files, BUILD COMPLETE marker found"
    else
      fail "8" "Build status file exists but doesn't say BUILD COMPLETE"
    fi
  else
    log "⚠️ No build-status.txt but ${file_count} files produced — proceeding with caution"
  fi
}

# =============================================================================
# STEP 9: CODE REVIEW (with fix-and-retry)
# =============================================================================
step9_code_review() {
  local attempt=1

  while [ $attempt -le $MAX_RETRIES ]; do
    log "🔍 Step 9: CODE REVIEW (attempt ${attempt}/${MAX_RETRIES})..."

    local file_count=$(find "${PROJECT_DIR}/src" -type f -not -path '*/node_modules/*' -not -path '*/.git/*' -not -path '*/.next/*' | wc -l | tr -d ' ')
    if [ "$file_count" -lt 5 ]; then
      fail "9 (gate)" "src/ has fewer than 5 files"
    fi

    local prev_issues=""
    if [ -f "${PROJECT_DIR}/docs/10_code-review.md" ] && [ $attempt -gt 1 ]; then
      prev_issues="PREVIOUS REVIEW FOUND UNFIXED CRITICAL ISSUES. Read ${PROJECT_DIR}/docs/10_code-review.md for what failed last time. Fix those issues FIRST, then do a full review."
    fi

    openclaw agent --agent vishwakarma --timeout 300 --message "
STEP 9 ONLY — CODE REVIEW (attempt ${attempt}/${MAX_RETRIES})

${prev_issues}

Read skills/gstack/review/SKILL.md for the review framework.
Review ALL code in ${PROJECT_DIR}/src/ (exclude node_modules, .next, .git).

Check for:
1. DRY violations
2. Error handling gaps
3. Security issues (hardcoded secrets, SQL injection, XSS)
4. Missing edge cases
5. Dead code
6. Performance issues (N+1 queries, unbounded loops)

Write ${PROJECT_DIR}/docs/10_code-review.md with:
- For each finding: severity (CRITICAL/WARNING/INFO), file, line, issue, fix
- CRITICAL issues must be FIXED directly in the code, not just noted

End with a summary line EXACTLY like:
REVIEW SUMMARY: X critical, Y warnings, Z info

If any CRITICAL issue could NOT be fixed, add:
REVIEW VERDICT: FAIL — [reason]
Otherwise:
REVIEW VERDICT: PASS
" 2>&1 || fail "9" "Code review sub-agent failed"

    check_file "${PROJECT_DIR}/docs/10_code-review.md" "9"
    check_verdict "${PROJECT_DIR}/docs/10_code-review.md" "REVIEW VERDICT:" "9" "Code review must contain 'REVIEW VERDICT: PASS/FAIL'"

    if grep -qi "REVIEW VERDICT:.*PASS" "${PROJECT_DIR}/docs/10_code-review.md"; then
      log "✅ Code review PASSED on attempt ${attempt}"
      return 0
    fi

    if [ $attempt -eq $MAX_RETRIES ]; then
      log "🆘 Code review FAILED after ${MAX_RETRIES} attempts — escalating to PB"
      openclaw system event --text "🆘 Daily build needs help: Code review failed after ${MAX_RETRIES} fix attempts. See docs/10_code-review.md for unfixed issues." --mode now 2>/dev/null || true
      fail "9" "Code review FAILED after ${MAX_RETRIES} attempts — needs human help"
    fi

    log "⚠️ Code review FAILED on attempt ${attempt} — fixing and retrying..."
    attempt=$((attempt + 1))
  done
}

# =============================================================================
# STEP 10: TEST + QA (with fix-and-retry)
# =============================================================================
step10_test() {
  local attempt=1

  while [ $attempt -le $MAX_RETRIES ]; do
    log "🧪 Step 10: TEST + QA (attempt ${attempt}/${MAX_RETRIES})..."
    check_file "${PROJECT_DIR}/docs/10_code-review.md" "10 (gate)"

    local prev_failures=""
    if [ -f "${PROJECT_DIR}/docs/11_test-results.md" ] && [ $attempt -gt 1 ]; then
      prev_failures="PREVIOUS QA RUN FAILED. Read ${PROJECT_DIR}/docs/11_test-results.md for what broke. Fix those bugs in the source code FIRST, then re-run ALL tests."
    fi

    openclaw agent --agent vishwakarma --timeout 600 --message "
STEP 10 ONLY — TEST + QA (attempt ${attempt}/${MAX_RETRIES})

${prev_failures}

Read these files:
- ${PROJECT_DIR}/docs/07_test-plan.md (acceptance criteria — this is your checklist)
- ${PROJECT_DIR}/docs/05_user-journey.md (user flows to verify)
- ${PROJECT_DIR}/docs/10_code-review.md (known issues)

${prev_failures:+FIRST: Fix all bugs from the previous test run. Then:}

Execute QA on ${PROJECT_DIR}/src/:
1. npm install && npm test (if test script exists)
2. npm run dev (background, wait for startup)
3. Walk through EVERY user flow from the test plan:
   - Landing page, core features, auth, dashboard
   - Happy paths AND error paths
4. Check for runtime errors, broken links, console errors
5. Kill dev server and close browser tabs when done

Write ${PROJECT_DIR}/docs/11_test-results.md with:
- For each acceptance test from 07_test-plan.md: PASS or FAIL + details
- Unit/integration test results
- Runtime errors found
- Broken pages/features

End with EXACTLY one of:
QA VERDICT: PASS
QA VERDICT: PASS WITH ISSUES — [summary]
QA VERDICT: FAIL — [summary]
" 2>&1 || fail "10" "Test sub-agent failed"

    check_file "${PROJECT_DIR}/docs/11_test-results.md" "10"
    check_verdict "${PROJECT_DIR}/docs/11_test-results.md" "QA VERDICT:" "10" "Test results must contain 'QA VERDICT: PASS/FAIL'"

    if grep -qi "QA VERDICT:.*PASS" "${PROJECT_DIR}/docs/11_test-results.md"; then
      log "✅ QA PASSED on attempt ${attempt}"
      return 0
    fi

    if [ $attempt -eq $MAX_RETRIES ]; then
      log "🆘 QA FAILED after ${MAX_RETRIES} attempts — escalating to PB"
      openclaw system event --text "🆘 Daily build needs help: QA failed after ${MAX_RETRIES} fix-and-retry attempts. See docs/11_test-results.md for remaining failures." --mode now 2>/dev/null || true
      fail "10" "QA FAILED after ${MAX_RETRIES} attempts — needs human help"
    fi

    log "⚠️ QA FAILED on attempt ${attempt} — fixing bugs and retrying..."
    attempt=$((attempt + 1))
  done
}

# =============================================================================
# STEP 11: DEPLOY
# =============================================================================
step11_deploy() {
  log "🚀 Step 11: DEPLOY..."
  check_file "${PROJECT_DIR}/docs/11_test-results.md" "11 (gate)"

  openclaw agent --agent vishwakarma --timeout 600 --message "
STEP 11 ONLY — DEPLOY

Deploy the MVP from ${PROJECT_DIR}/src/ to Vercel (or equivalent free hosting).

Steps:
1. cd ${PROJECT_DIR}/src
2. Ensure .env.example exists
3. Set up Supabase if needed (see credentials.md for account details)
4. Deploy: npx vercel --yes
5. Verify live URL loads in browser (profile: vishwakarma)
6. Close browser tabs when done

Write ${PROJECT_DIR}/docs/12_deploy.md with:
- Live URL
- Hosting provider
- Database setup status
- Environment variables needed
- Verification status

End with EXACTLY:
DEPLOY STATUS: LIVE — [url]
or
DEPLOY STATUS: FAILED — [reason]
" 2>&1 || fail "11" "Deploy sub-agent failed"

  check_file "${PROJECT_DIR}/docs/12_deploy.md" "11"
  check_verdict "${PROJECT_DIR}/docs/12_deploy.md" "DEPLOY STATUS:" "11" "Deploy must contain 'DEPLOY STATUS: LIVE/FAILED'"
}

# =============================================================================
# STEP 12: PUSH TO GITHUB
# =============================================================================
step12_push() {
  log "📤 Step 12: PUSH TO GITHUB..."
  check_file "${PROJECT_DIR}/docs/12_deploy.md" "12 (gate)"
  push_to_github "🏗️ ${DATE}: ${SLUG} — daily build complete"
}

# =============================================================================
# STEP 13: REPORT
# =============================================================================
step13_report() {
  log "📋 Step 13: REPORT..."

  openclaw agent --agent vishwakarma --timeout 300 --message "
STEP 13 ONLY — FINAL REPORT

Read ALL docs in ${PROJECT_DIR}/docs/ (01_ through 12_).

Write THREE things:

1. ${PROJECT_DIR}/docs/13_report.md — Full summary:
   - Problem discovered
   - CEO review verdict + reasoning
   - Analysis highlights
   - User journey summary
   - What was built (tech stack, features)
   - Code review findings
   - Test results
   - Live URL (from 12_deploy.md)
   - GitHub: https://github.com/wholeinsoul/vishwakarma-builds/tree/main/projects/${DATE}-${SLUG}
   - Honest assessment: is this viable?

2. Update research/problems-log.md with this problem entry

3. Update memory/${DATE}.md with today's work summary

4. Deliver morning report to Telegram:
   🏗️ **Vishwakarma Daily Build — ${DATE}**
   🔍 **Problem:** [one line]
   🎯 **CEO Verdict:** BUILD + differentiation gap
   📊 **Scores:** Market X/10 | Timing X/10 | Feasibility X/10 | Revenue X/10
   🧭 **User Journey:** [key persona + core flow]
   🎲 **Top Risk:** [#1 assumption + validation status]
   🔨 **Built:** [what + tech stack]
   🧪 **Tests:** X passed, X failed — QA verdict
   🔍 **Code Review:** X critical, X warnings, X info
   🚀 **Live:** [URL]
   📤 **GitHub:** [link]
   💡 **Honest Take:** [2-3 sentences]
" 2>&1 || fail "13" "Report sub-agent failed"

  check_file "${PROJECT_DIR}/docs/13_report.md" "13"

  log "📝 Updating repo README..."
  update_readme
  log "✅ Pipeline complete!"
}

# =============================================================================
# UPDATE README
# =============================================================================
update_readme() {
  local REPO_DIR="${WORKSPACE}/vishwakarma-builds"
  local README="${REPO_DIR}/README.md"

  if [ ! -f "$README" ]; then
    log "⚠️ README.md not found, skipping"
    return 0
  fi

  local VERDICT="✅ BUILD"
  if grep -qi "DECISION:.*SKIP" "${PROJECT_DIR}/docs/02_ceo-review.md" 2>/dev/null; then
    VERDICT="⏭️ SKIP"
  elif grep -qi "DECISION:.*PIVOT" "${PROJECT_DIR}/docs/02_ceo-review.md" 2>/dev/null; then
    VERDICT="🔄 PIVOT"
  fi

  local PROBLEM=$(grep -A2 "## Problem Description\|### Problem Description" "${PROJECT_DIR}/docs/01_idea-data.md" 2>/dev/null | grep -v "^#\|^--\|^$" | head -1 | cut -c1-100)
  if [ -z "$PROBLEM" ]; then
    PROBLEM="See project docs"
  fi

  local DISPLAY_DATE=$(date -j -f "%Y-%m-%d" "${DATE}" "+%b %d" 2>/dev/null || echo "${DATE}")
  local NEW_ROW="| ${DISPLAY_DATE} | [**${SLUG}**](projects/${DATE}-${SLUG}/) | ${PROBLEM} | ${VERDICT} |"

  if grep -q "${DATE}-${SLUG}" "$README"; then
    log "⚠️ README already has entry for ${DATE}-${SLUG}"
    return 0
  fi

  local LAST_ROW_LINE=$(grep -n "^| .* | \[" "$README" | tail -1 | cut -d: -f1)
  if [ -n "$LAST_ROW_LINE" ]; then
    sed -i '' "${LAST_ROW_LINE}a\\
${NEW_ROW}" "$README"
  fi

  cd "$REPO_DIR"
  git add README.md
  git commit -m "📋 Add ${DATE} ${SLUG} to README" 2>/dev/null || log "⚠️ Nothing to commit"
  git push origin main 2>/dev/null || log "⚠️ Push failed"
  log "✅ README updated"
}

# =============================================================================
# MAIN
# =============================================================================
main() {
  log "🚀 Vishwakarma Daily Build Pipeline v2 — ${DATE}"
  log "📋 13 steps with verdict-based gates"
  mkdir -p "${WORKSPACE}/tmp"

  step1_scrape
  step2_ceo_review
  step3_analysis
  step4_user_journey
  step5_assumptions
  step6_test_plan
  step7_eng_review
  step8_build
  step9_code_review
  step10_test
  step11_deploy
  step12_push
  step13_report

  log "🏁 All 13 steps completed!"
  rm -f "${WORKSPACE}/tmp/today-slug.txt"
}

main "$@"
