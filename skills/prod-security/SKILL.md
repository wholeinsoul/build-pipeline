---
name: prod-security
description: Production security checklist for AI-generated code. Use when building, reviewing, or deploying any production application. Covers the 20 most common security and reliability failures in vibe-coded apps — rate limiting, auth, input sanitization, secrets management, payment verification, database performance, error handling, session management, pagination, password resets, env validation, asset delivery, CORS, async operations, connection pooling, authorization, health checks, logging, backups, and type safety. Triggers on "security review", "production checklist", "deploy checklist", "hardening", "security audit", "before deploy", "production ready".
---

# Production Security Checklist

20 critical failures that sink shipped apps. Check every one before deploying.

## Usage

Run this checklist against any codebase before production deploy. For each item:
- **PASS** — verified in code with file:line reference
- **FAIL** — missing, fix immediately
- **N/A** — not applicable to this project (must justify)

Read `references/checklist.md` for the full checklist with detection patterns and fix examples.

## Quick Scan

Grep the codebase for obvious violations first:

```bash
# Hardcoded secrets
grep -rn "sk_live\|sk_test\|API_KEY.*=.*['\"]" src/ --include="*.ts" --include="*.js"

# localStorage auth tokens
grep -rn "localStorage.*token\|localStorage.*auth\|localStorage.*session" src/

# Missing rate limiting
grep -rn "app.post\|app.get\|router.post\|router.get" src/ | wc -l
# Then check: grep -rn "rateLimit\|rate-limit\|throttle" src/

# No input sanitization
grep -rn "req.body\.\|req.query\.\|req.params\." src/ | grep -v "zod\|validate\|sanitize\|schema"

# Unverified webhooks
grep -rn "webhook\|stripe\|razorpay" src/ | grep -v "verify\|signature\|constructEvent"

# No pagination
grep -rn "findMany\|select \*\|SELECT \*" src/ | grep -v "limit\|LIMIT\|take\|pagination"

# No error boundaries (React)
grep -rn "ErrorBoundary" src/ | wc -l

# Expired sessions check
grep -rn "maxAge\|expiresIn\|exp:" src/ | wc -l
```

## Integration with Build Pipeline

This skill is used by:
- **Step 9 (Code Review)** — Distinguished Engineer runs this checklist
- **Step 10 (Test + QA)** — Principal QA Engineer verifies fixes
- **Step 7 (Eng Review)** — Chief Architect designs for these from the start

## Severity Levels

- 🔴 **CRITICAL** — Exploitable in production. Fix before deploy. No exceptions.
- 🟡 **HIGH** — Will cause failures at scale or data loss. Fix before production traffic.
- 🟢 **MEDIUM** — Best practice. Fix within first week of launch.
