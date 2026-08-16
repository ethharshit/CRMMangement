# Multi-Brand Two-Wheeler Dealership CRM

Production-oriented, Docker-based CRM + stock + sales + service management for a multi-brand two-wheeler dealership (Bajaj / Honda / TVS / any brand the Admin creates). One codebase, one database, strict per-brand isolation via `business_id` + `brand_id` on every record.

**Stack:** Next.js 14 (App Router, TypeScript, server actions) · Tailwind CSS · Drizzle ORM · PostgreSQL 16 · ExcelJS · bcryptjs · Vitest.

---

## Quick start (Docker)

```bash
docker compose up --build
```

Then open **http://localhost:3000**.

The stack starts PostgreSQL, applies migrations, seeds demo data (idempotent — skipped if data exists), and serves the app.

### Demo logins (seeded)

| Role | Login | Password | Where |
|---|---|---|---|
| Global Admin | `admin@abcmotors.in` | `Admin@123` | `/admin/login` (also any brand login) |
| Bajaj Sales Person | `ravi@abcmotors.in` | `Pass@123` | `/bajaj/login` |
| Honda Sales Person | `priya@abcmotors.in` | `Pass@123` | `/honda/login` |
| TVS Sales Person | `neha@abcmotors.in` | `Pass@123` | `/tvs/login` |
| Service Advisor (Bajaj + Honda) | `sandeep@abcmotors.in` | `Pass@123` | `/bajaj/login` or `/honda/login` |

Employee ID also works as the login (e.g. `EMP-0002`).

### Starting empty instead of with demo data

In `docker-compose.yml` set `SEED_DEMO: "false"`, then `docker compose up --build`. Visit `/setup` to create the business and the first global Admin, then create brands from `/admin/brands/new`.

---

## Local development (without Docker)

```bash
# 1. Postgres (any local instance) — create db + user, then:
cp .env.example .env            # edit DATABASE_URL
npm install
npm run db:migrate              # applies ./drizzle SQL migrations (waits for DB)
npm run db:seed                 # optional demo data (idempotent)
npm run dev                     # http://localhost:3000
npm test                        # vitest unit tests
```

Schema changes: edit `src/db/schema.ts`, then `npm run db:generate` to emit a new migration.

---

## What's implemented (mapped to the specification)

- **Architecture (§1–2, §9, §30):** Business → Brand → Users/Stock/Enquiries/Sales/Service. Dynamic `[brandSlug]` routes (`/bajaj/login`, `/honda/dashboard`, …) — nothing brand-specific is hardcoded. All 27 spec tables with the required unique constraints (VIN, engine no, brand slug, business+mobile, business+employeeId) and indexes.
- **Setup (§3):** `/setup` collects admin + business details (INR, DD/MM/YYYY, Asia/Kolkata), then redirects to `/admin/login`.
- **Brand workspaces (§5):** Admin creates unlimited brands with code/slug/prefixes/accent colour/contacts. Slug validation (lowercase, `[a-z0-9-]`, reserved paths blocked). Bootstrap options: blank / default / copy-from-brand / Bajaj / Honda / TVS templates. Creating a brand auto-provisions login, dashboard, all modules, default workflow and report layout.
- **Roles & access (§6–8, §31):** Exactly three roles; Admin has GLOBAL or BRANDS access *scope*. Every brand page and server action re-verifies: user active → brand active → brand assignment (or global admin) → role permission. Login checks assignment, rate-limits (5 fails/10 min), records failures to the audit log. Sessions are server-side (DB table + httpOnly cookie), auto-expiring (`SESSION_HOURS`, sliding).
- **Brand isolation (§9, §35):** Every query filters by the brand id resolved server-side from the slug — a Bajaj Sales Person literally cannot query Honda rows, and opening `/honda/dashboard` redirects with "not assigned to this brand".
- **Workflows per brand (§10):** Enquiry statuses, service statuses, lost reasons, sources, service types, stock-intake rules (doc label e.g. Purchase Bill vs Challan, required purchase amount / mfg date, VIN/engine validation) — all stored in DB per brand, edited at `/{slug}/workflow`, changing one brand never touches another.
- **Stock (§15):** Single-entry form (Admin only) driven by the brand's intake config; statuses IN-STOCK / RESERVED / SOLD-OUT-STOCK / DEMO / DAMAGED / RETURNED / CANCELLED; VIN + engine globally unique; audited edits (VIN change, engine change, purchase-amount change). **Excel bulk import** with header auto-mapping, per-row validation (missing fields, bad dates/amounts, in-file duplicates, already-in-DB duplicates), preview of valid/invalid rows, and commit that never overwrites existing stock.
- **Enquiries (§16):** Full field set, per-brand numbering (`BAJ-ENQ-2026-0001`), per-brand statuses, mandatory lost reason, full timeline (notes, status from→to, user, timestamps, next follow-up).
- **Sale wizard (§17):** Enquiry → available IN-STOCK vehicles of that brand (model-filtered, purchase rate hidden from Sales) → **Reserve** (transaction + conditional update: two users can never reserve the same VIN — verified with a concurrent test) → sale details (Cash/Finance/Mixed) → **Finalize in one transaction**: sale + `sold_by_user_id`/name/employee-id, stock → SOLD with denormalized customer/sale date/invoice/bill/finance, enquiry → Won/Sold, reservation cleared, audit written, notification created. Same VIN can never be sold twice. Sales Persons can release only their own reservations.
- **Attribution (§18):** Sold-by is immutable to Sales Persons. Admin sold-vehicle screen has the exact spec columns + filters (brand, salesperson, dates, model, VIN, invoice, payment, finance co). Admin-only **attribution correction** and **sale reversal**, both requiring a reason, both logging previous and new values.
- **Service (§13, §19):** Search sold vehicles by name/mobile/VIN/engine/registration/invoice; job cards with per-brand statuses, labour/parts items, discount/tax, delivery with auto invoice number and next-service date/km. Closed (Delivered) job cards lock.
- **Reports & Excel (§20–24):** On-screen brand report rendered from the brand's stored template; **Bajaj worksheet with the exact §21 columns**; **Honda worksheet with the exact §22 columns including the `DIFFRENCE` heading (computed Bill − Purchase, UI shows "Difference")**; TVS/future brands get a fully configurable column layout (source field, heading, order, format) editable at `/{slug}/workflow`, copyable at brand creation. Export one brand, or **all brands as one workbook with a worksheet per brand**. Purchase-amount/margin columns are stripped for non-admin users, in the UI *and* in exports. Filters on status and purchase/sale date ranges. Print via browser print styles.
- **Dashboards (§25–27):** Admin consolidated (brands, users, stock, reserved, monthly sales, purchase value, gross margin, per-brand table, sales-by-employee) + per-brand admin view; Sales Person (my enquiries, due/overdue follow-ups, interested, bookings, my reservations, my monthly sales, stock by model); Service Advisor (appointments, open jobs, waiting approval/parts, ready, completed).
- **Customers (§28):** One business-level master deduped by mobile; created automatically at sale finalization; brand users see only their brands' transactions, global Admin sees cross-brand history.
- **Numbering (§29):** Per-brand, per-type, per-year atomic sequences (`INSERT … ON CONFLICT … RETURNING`), prefixes configurable per brand at creation.
- **Audit (§32):** user/employee-id/role/brand/action/module/record/prev/new/reason/IP/time for logins (incl. failures), business updates, brand create/toggle, user changes, stock create/edit/import, VIN/engine/purchase changes, allocation, release, finalization, attribution correction, reversal, workflow changes, job-card closure. Everything is soft-state (active flags) — no hard deletes.
- **Tests (§36-adjacent):** Vitest unit tests for slug rules, numbering format, Honda difference, INR/date formatting; plus the repo was verified end-to-end against live Postgres (all pages, isolation redirects, export auth 401/403, workbook contents, reservation race).

## Honest scope notes

- **PDF:** reports/job cards are print-styled (browser Print → Save as PDF). A server-side PDF renderer (e.g. Playwright/pdfkit) is the natural next step.
- **Import column mapping** is automatic by header name (Bajaj/Honda/general synonyms); a manual drag-to-remap UI is not built — fix headers in Excel and re-upload if a column isn't recognized.
- **Workflow editor** uses ordered text lists + checkboxes rather than drag-and-drop; stock approval / sale approval flags are stored and shown but no approval queue UI exists yet.
- **Password reset** is Admin-driven (Users → Reset); no SMTP email flow.
- **Login rate limiting** is per-app-instance (in-memory). Behind a multi-replica deployment, move it to Postgres/Redis.
- **Logos** are URL-based (no file upload storage).
- Appointments table exists and feeds the advisor dashboard, but the day-to-day flow centers on job cards.

## Production deployment

1. Build the image (`docker build -t dealership-crm .`) and run behind a reverse proxy (Caddy/Nginx) with HTTPS.
2. Use a managed/hardened PostgreSQL; set a strong `DATABASE_URL` and `SEED_DEMO=false`.
3. Set `SESSION_HOURS` to policy; back up the `dbdata` volume (`pg_dump` on cron).
4. Scale: the app is stateless apart from the in-memory login limiter — externalize it before running multiple replicas.

## Project layout

```
src/db/schema.ts        # all tables, enums, indexes
src/db/seed.ts          # idempotent demo seed
drizzle/                # generated SQL migrations
scripts/migrate.ts      # migration runner (waits for DB)
src/lib/                # auth, guards, numbering, audit, defaults, report engine
src/lib/actions/        # server actions per domain (auth, admin, stock, enquiry, sale, service, settings)
src/app/admin/          # global admin console
src/app/[brandSlug]/    # dynamic brand workspaces
src/app/api/export/     # Excel export endpoint
```
