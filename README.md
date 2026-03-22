# Build Pipeline 🏗️

**The framework for going from idea to shipped MVP.**

This repo contains the *process* — not the output. Individual project builds live in [vishwakarma-builds](https://github.com/wholeinsoul/vishwakarma-builds). This repo is the thinking behind how we decide what to build, how we build it, and how we know it's done.

## What's Here

```
├── DAILY-PROCESS.md          # The 13-step pipeline — mandatory for every build
├── scripts/
│   └── daily-build.sh        # Orchestrator — runs pipeline with verdict-based gates
├── skills/                   # Frameworks referenced by pipeline steps
│   ├── ceo-review.md         # Step 2: Challenge the problem (plan-ceo-review)
│   ├── eng-review.md         # Step 7: Architecture review (plan-eng-review)
│   ├── code-review.md        # Step 9: Pre-landing code review
│   └── business-analysis.md  # Step 3: Market analysis + 60-sec pitch
└── CHANGELOG.md              # Process evolution log
```

## Philosophy

- **The process is the product.** Good process produces good output consistently. Bad process produces good output by accident.
- **Boring problems pay bills.** We build solutions for problems people actually complain about — not moonshots.
- **SKIPs are correct decisions.** Not building something that doesn't make business sense is a win, not a failure. 10 SKIPs in a row is fine.
- **Verdict-based gates, not vibes.** Every step must produce an explicit verdict (BUILD/SKIP, GO/NO-GO, PASS/FAIL). The pipeline checks content, not just file existence.
- **Revenue lens.** Every idea must pass: "Would someone pay $10-50/month for this?"

## Pipeline Overview

```
SCRAPE → CEO REVIEW → ANALYSIS → USER JOURNEY → RISKIEST ASSUMPTIONS
    → TEST PLAN → ENG REVIEW → BUILD → CODE REVIEW → TEST + QA
    → DEPLOY → PUSH → REPORT
```

**Key gates that kill the pipeline:**
- Step 2: `DECISION: SKIP` → stop, commit research, move on
- Step 3: `VERDICT: NO-GO` → stop
- Step 9: `REVIEW VERDICT: FAIL` → stop
- Step 10: `QA VERDICT: FAIL` → stop

See [DAILY-PROCESS.md](DAILY-PROCESS.md) for the full specification.

## Usage

The daily cron job runs:
```bash
bash scripts/daily-build.sh
```

Each step spawns a separate sub-agent with clean context. Gates enforce that the previous step's output exists AND contains the required verdict before proceeding.

## Evolution

This framework evolves. See [CHANGELOG.md](CHANGELOG.md) for what changed and why.

## License

MIT
