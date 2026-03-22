# Production Security Checklist — Full Reference

20 failures that sink shipped apps. Each entry: what breaks, how to detect, how to fix.

---

## 1. No Rate Limiting on API Routes 🔴

**What breaks:** Anyone can spam your backend into a $500 bill overnight.

**Detect:**
```bash
# Count API routes vs rate limit usage
grep -rn "app.post\|app.get\|router.post\|router.get" src/ | wc -l
grep -rn "rateLimit\|rate-limit\|throttle" src/ | wc -l
# If routes >> rate limits, you're exposed
```

**Fix (Express/Fastify):**
```typescript
import rateLimit from 'express-rate-limit';
const limiter = rateLimit({ windowMs: 15 * 60 * 1000, max: 100 });
app.use('/api/', limiter);
// Stricter for auth: max 5 attempts per 15 min
app.use('/api/auth/', rateLimit({ windowMs: 15 * 60 * 1000, max: 5 }));
```

**Fix (Next.js API routes):** Use `@upstash/ratelimit` with Redis, or Vercel's built-in rate limiting.

---

## 2. Auth Tokens in localStorage 🔴

**What breaks:** One XSS attack = every user account compromised. localStorage is accessible to any JS on the page.

**Detect:**
```bash
grep -rn "localStorage.*token\|localStorage.*auth\|localStorage.*jwt\|localStorage.*session" src/
```

**Fix:** Use httpOnly cookies. The token never touches JavaScript.
```typescript
res.cookie('session', token, {
  httpOnly: true,   // JS can't read it
  secure: true,     // HTTPS only
  sameSite: 'lax',  // CSRF protection
  maxAge: 7 * 24 * 60 * 60 * 1000 // 7 days
});
```

**If using Supabase:** `supabase.auth` handles this correctly by default — don't override with localStorage.

---

## 3. No Input Sanitization on Forms 🔴

**What breaks:** SQL injection still works in 2026. Your AI didn't tell you that.

**Detect:**
```bash
# Raw req.body usage without validation
grep -rn "req.body\.\|req.query\.\|req.params\." src/ | grep -v "zod\|validate\|sanitize\|schema\|parse"
# String interpolation in SQL
grep -rn "SELECT.*\${.*}\|INSERT.*\${.*}\|UPDATE.*\${.*}\|DELETE.*\${.*}" src/
```

**Fix:** Validate every input at the boundary with Zod:
```typescript
import { z } from 'zod';
const CreateUserSchema = z.object({
  name: z.string().min(1).max(100),
  email: z.string().email(),
  age: z.number().int().min(13).max(150),
});
const data = CreateUserSchema.parse(req.body); // throws on invalid
```

**For SQL:** Always use parameterized queries. Never interpolate user input.

---

## 4. Hardcoded API Keys in Frontend 🔴

**What breaks:** Someone WILL find them within 48 hours of launch.

**Detect:**
```bash
grep -rn "sk_live\|sk_test\|API_KEY.*=.*['\"].*[a-zA-Z0-9]" src/ --include="*.ts" --include="*.tsx" --include="*.js"
grep -rn "NEXT_PUBLIC_.*SECRET\|NEXT_PUBLIC_.*KEY" .env* src/
```

**Fix:**
- Server-side keys: environment variables, never in client code
- `NEXT_PUBLIC_` prefix = exposed to browser. Only use for truly public keys (Supabase anon key, Stripe publishable key)
- Secret keys (Stripe secret, OpenAI, database) → server-side only, API routes

---

## 5. Payment Webhooks with No Signature Verification 🔴

**What breaks:** Anyone can fake a successful payment event. Free products for everyone.

**Detect:**
```bash
grep -rn "webhook\|stripe\|razorpay" src/ | grep -v "verify\|signature\|constructEvent"
```

**Fix (Stripe):**
```typescript
const sig = req.headers['stripe-signature'];
const event = stripe.webhooks.constructEvent(req.rawBody, sig, process.env.STRIPE_WEBHOOK_SECRET);
// ONLY trust event data after verification
```

**Fix (Razorpay):**
```typescript
const generated = crypto.createHmac('sha256', secret)
  .update(order_id + '|' + payment_id).digest('hex');
if (generated !== razorpay_signature) throw new Error('Invalid signature');
```

---

## 6. No Database Indexing on Queried Fields 🟡

**What breaks:** Works fine at 100 users. Completely dies at 1,000.

**Detect:**
```bash
# Find WHERE clauses and check if those columns are indexed
grep -rn "WHERE\|findMany.*where\|.eq(\|.match(" src/
# Check migration files for CREATE INDEX
grep -rn "CREATE INDEX\|createIndex\|.index(" src/ supabase/
```

**Fix:** Index every column that appears in WHERE, ORDER BY, or JOIN:
```sql
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_reminders_user_time ON reminders(user_id, scheduled_time);
```

**Rule of thumb:** If you query it, index it.

---

## 7. No Error Boundaries in UI 🟡

**What breaks:** One crash = white screen = user never comes back.

**Detect:**
```bash
grep -rn "ErrorBoundary" src/ | wc -l
# Should be >0 for any React app
```

**Fix (React):**
```tsx
class ErrorBoundary extends React.Component {
  state = { hasError: false };
  static getDerivedStateFromError() { return { hasError: true }; }
  componentDidCatch(error, info) { logError(error, info); }
  render() {
    if (this.state.hasError) return <FallbackUI />;
    return this.props.children;
  }
}
// Wrap at layout level
<ErrorBoundary><App /></ErrorBoundary>
```

---

## 8. Sessions That Never Expire 🔴

**What breaks:** Stolen token = permanent access to that account. Forever.

**Detect:**
```bash
grep -rn "maxAge\|expiresIn\|exp:\|ttl" src/ | wc -l
# Also check JWT creation for exp claim
grep -rn "sign(\|jwt\.\|createToken" src/
```

**Fix:**
- Access tokens: 15 min - 1 hour
- Refresh tokens: 7-30 days
- Session cookies: maxAge set explicitly
- Add logout endpoint that invalidates server-side

---

## 9. No Pagination on Database Queries 🟡

**What breaks:** One fetch loads your entire database into memory.

**Detect:**
```bash
grep -rn "findMany\|select \*\|SELECT \*\|\.from(" src/ | grep -v "limit\|LIMIT\|take\|\.range("
```

**Fix:**
```typescript
// Supabase
const { data } = await supabase.from('items').select('*').range(0, 49);
// Prisma
const items = await prisma.item.findMany({ take: 50, skip: page * 50 });
```

**Rule:** Every list query must have a LIMIT. No exceptions.

---

## 10. Password Reset Links That Don't Expire 🔴

**What breaks:** Old email in someone's inbox = instant account takeover.

**Detect:**
```bash
grep -rn "reset.*token\|forgot.*password\|resetPassword" src/
# Check if expiry is set
grep -rn "expires\|expiry\|validUntil\|created_at.*interval" src/
```

**Fix:**
- Reset tokens expire in 15-60 minutes
- Single use — invalidate after first use
- Store hashed, not plain

---

## 11. No Environment Variable Validation at Startup 🟡

**What breaks:** App silently breaks in production with zero error message.

**Detect:**
```bash
grep -rn "process.env\." src/ | head -20
# Check if there's startup validation
grep -rn "required.*env\|env.*required\|validateEnv\|envalid\|t3-env" src/
```

**Fix:**
```typescript
// At app startup (index.ts / config.ts)
const required = ['DATABASE_URL', 'OPENAI_API_KEY', 'STRIPE_SECRET'];
for (const key of required) {
  if (!process.env[key]) {
    console.error(`❌ Missing required env var: ${key}`);
    process.exit(1);
  }
}
```

---

## 12. Images Uploaded Directly to Server 🟢

**What breaks:** No CDN = 8 second load times + massive hosting bill.

**Detect:**
```bash
grep -rn "multer\|upload.*file\|writeFile.*upload\|fs.write.*image" src/
# Check if using cloud storage
grep -rn "S3\|cloudinary\|supabase.*storage\|uploadthing\|vercel.*blob" src/
```

**Fix:** Use Supabase Storage, Cloudinary, Vercel Blob, or S3. Never write uploads to local disk in production.

---

## 13. No CORS Policy 🟡

**What breaks:** Any website on the internet can make requests to your API.

**Detect:**
```bash
grep -rn "cors\|Access-Control" src/
# Dangerous: cors() with no options = allow everything
grep -rn "cors()" src/
```

**Fix:**
```typescript
app.use(cors({
  origin: ['https://yourdomain.com'],
  credentials: true,
  methods: ['GET', 'POST', 'PUT', 'DELETE'],
}));
```

---

## 14. Emails Sent Synchronously in Request Handlers 🟡

**What breaks:** One slow SMTP server = your entire app hangs.

**Detect:**
```bash
grep -rn "sendMail\|sendEmail\|resend.emails.send" src/ 
# Check if it's inside a request handler (app.post, router.post)
```

**Fix:** Queue emails. Use a background job (BullMQ, Inngest) or fire-and-forget:
```typescript
// Don't await email in the request handler
void sendWelcomeEmail(user.email); // fire and forget
res.json({ success: true }); // respond immediately
```

---

## 15. No Database Connection Pooling 🟡

**What breaks:** First traffic spike = database crashes.

**Detect:**
```bash
# Check for new connection per request
grep -rn "new Pool\|createConnection\|createClient" src/ | wc -l
# Should be 1 (singleton)
```

**Fix:** Single pool at startup, reuse across requests:
```typescript
// db.ts — singleton
const pool = new Pool({ connectionString: process.env.DATABASE_URL, max: 20 });
export default pool;
```

**Supabase:** Handled automatically. Use the Supabase client singleton.

---

## 16. Admin Routes with No Role Checks 🔴

**What breaks:** Any logged-in user can access your admin panel.

**Detect:**
```bash
grep -rn "admin\|/admin\|isAdmin\|role.*admin" src/
# Check if middleware exists
grep -rn "requireAdmin\|checkRole\|authorize" src/
```

**Fix:**
```typescript
const requireAdmin = (req, res, next) => {
  if (req.user?.role !== 'admin') return res.status(403).json({ error: 'Forbidden' });
  next();
};
app.use('/api/admin', requireAuth, requireAdmin);
```

**Supabase RLS:** Use row-level security policies that check `auth.jwt() ->> 'role'`.

---

## 17. No Health Check Endpoint 🟢

**What breaks:** Your app goes down silently. You find out from a client.

**Detect:**
```bash
grep -rn "health\|healthcheck\|/health\|/ready\|/alive" src/
```

**Fix:**
```typescript
app.get('/health', async (req, res) => {
  try {
    await db.query('SELECT 1'); // verify DB connection
    res.json({ status: 'ok', timestamp: new Date().toISOString() });
  } catch (err) {
    res.status(503).json({ status: 'error', error: err.message });
  }
});
```

---

## 18. No Logging in Production 🟢

**What breaks:** When something breaks you have zero idea where or why.

**Detect:**
```bash
grep -rn "console.log\|console.error" src/ | wc -l
grep -rn "winston\|pino\|bunyan\|logger" src/ | wc -l
```

**Fix:** Use structured logging (Pino for Node.js):
```typescript
import pino from 'pino';
const logger = pino({ level: process.env.LOG_LEVEL || 'info' });
logger.info({ userId, action: 'login' }, 'User logged in');
logger.error({ err, requestId }, 'Payment failed');
```

**Rule:** Every error path must log. Every critical action must log.

---

## 19. No Backup Strategy on Database 🟡

**What breaks:** One bad migration = all your user data. Gone.

**Detect:** Check hosting provider's backup settings. For Supabase: Dashboard → Database → Backups.

**Fix:**
- Enable automated daily backups (Supabase Pro does this)
- For free tier: scheduled `pg_dump` via cron
- Test restore procedure at least once
- Point-in-time recovery for production (Supabase Pro)

---

## 20. No TypeScript on AI-Generated Code 🟡

**What breaks:** AI writes confident, wrong, untyped code and you ship it anyway.

**Detect:**
```bash
# Check for .js files that should be .ts
find src/ -name "*.js" -not -path "*/node_modules/*" | wc -l
# Check tsconfig strict mode
grep -n "strict" tsconfig.json
```

**Fix:**
- `"strict": true` in tsconfig.json
- No `any` types without explicit justification
- Enable `noUncheckedIndexedAccess` for array safety
- Run `tsc --noEmit` in CI — type errors must block deploy

---

## Summary Table

| # | Issue | Severity | Category |
|---|-------|----------|----------|
| 1 | No rate limiting | 🔴 | API Security |
| 2 | Auth tokens in localStorage | 🔴 | Auth |
| 3 | No input sanitization | 🔴 | Input Validation |
| 4 | Hardcoded API keys | 🔴 | Secrets |
| 5 | Unverified payment webhooks | 🔴 | Payments |
| 6 | No database indexing | 🟡 | Performance |
| 7 | No error boundaries | 🟡 | UI Resilience |
| 8 | Sessions never expire | 🔴 | Auth |
| 9 | No pagination | 🟡 | Performance |
| 10 | Reset links don't expire | 🔴 | Auth |
| 11 | No env validation | 🟡 | Config |
| 12 | Uploads to server disk | 🟢 | Infrastructure |
| 13 | No CORS policy | 🟡 | API Security |
| 14 | Sync email in handlers | 🟡 | Performance |
| 15 | No connection pooling | 🟡 | Performance |
| 16 | Admin routes no role check | 🔴 | Authorization |
| 17 | No health check | 🟢 | Observability |
| 18 | No production logging | 🟢 | Observability |
| 19 | No backup strategy | 🟡 | Data Safety |
| 20 | No TypeScript strict mode | 🟡 | Type Safety |

**🔴 Critical (7):** 1, 2, 3, 4, 5, 8, 10, 16 — fix before deploy
**🟡 High (9):** 6, 7, 9, 11, 13, 14, 15, 19, 20 — fix before production traffic
**🟢 Medium (3):** 12, 17, 18 — fix within first week
