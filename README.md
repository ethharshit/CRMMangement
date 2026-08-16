# Multi-Brand Two-Wheeler Dealership CRM

A production-oriented, Docker-based CRM + Stock + Sales + Service management application for a two-wheeler dealership that operates **multiple brands** (Bajaj, Honda, TVS, Hero, Yamaha, Suzuki, or any brand the Admin creates) from **one codebase and one database**, with strict per-brand isolation.

**Stack:** Next.js 14 (App Router, TypeScript, server actions) · Tailwind CSS · Drizzle ORM · PostgreSQL 16 · ExcelJS · bcryptjs · Vitest · Docker Compose.

---

## Table of contents

1. [Key features](#1-key-features)
2. [Architecture](#2-architecture)
3. [Prerequisites](#3-prerequisites)
4. [Installation A — Docker (recommended)](#4-installation-a--docker-recommended)
5. [Installation B — Local development (no Docker)](#5-installation-b--local-development-no-docker)
6. [Environment variables](#6-environment-variables)
7. [Demo accounts](#7-demo-accounts)
8. [URL map](#8-url-map)
9. [Roles & permissions](#9-roles--permissions)
10. [Process guides (how to do everything)](#10-process-guides)
11. [Numbering formats](#11-numbering-formats)
12. [Database & migrations](#12-database--migrations)
13. [Running tests](#13-running-tests)
14. [Command cheat sheet](#14-command-cheat-sheet)
15. [Backup & restore](#15-backup--restore)
16. [Production deployment](#16-production-deployment)
17. [Troubleshooting](#17-troubleshooting)
18. [Security model](#18-security-model)
19. [Known limitations](#19-known-limitations)
20. [Project structure](#20-project-structure)

---

## 1. Key features

- **Unlimited brand workspaces** created by the Admin from the UI — no code changes. Each brand gets its own login page (`/{slug}/login`), dashboard, stock, enquiries, sales, service, reports, masters, numbering and workflow.
- **Strict brand isolation** — every record carries `business_id` + `brand_id`; every query filters by the brand resolved server-side from the URL slug, never by the slug alone. A Bajaj Sales Person cannot see or touch Honda data.
- **Three roles** (Admin, Sales Person, Service Advisor). Admin has a GLOBAL or selected-brands access *scope* (not a fourth role).
- **Stock management** with globally-unique VIN + engine numbers, seven statuses, single-entry form and validated **Excel bulk import** with preview and duplicate detection (never overwrites).
- **Guided enquiry → sale wizard** with race-safe vehicle reservation (two users can never reserve the same VIN) and single-transaction finalization that records permanent **sold-by attribution** (user id, name, employee id).
- **Admin-only attribution correction and sale reversal**, both requiring a mandatory reason, both fully audited with previous + new values.
- **Service module**: find sold vehicles by name / mobile / VIN / engine / registration / invoice, job cards with per-brand statuses, labour & parts items, delivery invoicing, next-service date/km.
- **Brand-specific Excel reports**: exact Bajaj layout, exact Honda layout (including the compatibility heading `DIFFRENCE` = Bill − Purchase, computed, never typed), fully configurable layouts for TVS and future brands, and multi-brand export as one workbook with one worksheet per brand.
- **Per-brand configurable workflows** stored in the database: enquiry statuses, service statuses, lost reasons, sources, service types, stock-intake rules (e.g. Bajaj "Purchase Bill" vs Honda "Challan" + mandatory manufacturing date).
- **Field-level security**: purchase amounts and margins are visible to Admin only — hidden in the UI *and* stripped from Excel exports for other roles.
- **Full audit log** (user, employee id, role, brand, action, module, record, previous → new values, reason, IP, timestamp) and soft-delete-only data policy.
- Server-side sessions, hashed passwords, login rate limiting, failed-login logging, automatic session expiry.

---

## 2. Architecture

```
Business / Dealership (ABC Motors)
 ├── Brand Workspace: Bajaj   (/bajaj/…)
 │     ├── Users (assigned)      ├── Enquiries → Sales
 │     ├── Models/Variants/Colours/Finance cos
 │     ├── Stock (VIN-level)     ├── Service job cards
 │     └── Workflow + Report template + Numbering
 ├── Brand Workspace: Honda   (/honda/…)   — fully separate config & data
 └── Brand Workspace: TVS     (/tvs/…)     — fully separate config & data
```

- **One codebase, one PostgreSQL database.** Isolation is data-level (`business_id`, `brand_id` on every brand-scoped table), enforced in every server query and server action — not just by URL.
- **Dynamic routing**: `src/app/[brandSlug]/…` serves every brand. Static routes (`/admin`, `/setup`, `/api`) take precedence and are reserved slugs.
- **Server actions** handle all writes; a shared guard (`requireBrandAccess`) re-verifies on every request that the user is active, the brand is active, the user is assigned to that brand (or is a global Admin), and the role permits the operation.
- **Customers** live at the business level (deduplicated by mobile number) so cross-brand duplicates are detected; **transactions remain brand-specific**.
- PostgreSQL is the single source of truth. Excel is used only for stock import and report export.

---

## 3. Prerequisites

| Option | Requirements |
|---|---|
| Docker (recommended) | Docker Engine 24+ and Docker Compose v2 (`docker compose version`) |
| Local development | Node.js 20+, npm 10+, PostgreSQL 14+ (16 recommended) |

No other services are needed. ~1 GB disk for images + data.

---

## 4. Installation A — Docker (recommended)

### Step 1 — Get the code

Unzip `dealership-crm.zip` (or clone your repo) and enter the folder:

```bash
cd dealership-crm
```

### Step 2 — Start the stack

```bash
docker compose up --build
```

What happens automatically, in order:

1. **`db`** container starts PostgreSQL 16 with database `dealership_crm` (data persisted in the `dbdata` volume) and waits until it passes a health check.
2. **`app`** container builds the Next.js production bundle, then on startup:
   - runs `scripts/migrate.ts` — waits for the DB and applies every SQL migration in `./drizzle`;
   - runs `src/db/seed.ts` — inserts demo data **only if the database is empty** (idempotent; also skipped when `SEED_DEMO=false`);
   - starts the production server on port **3000**.

### Step 3 — Open the app

Go to **http://localhost:3000**. You'll see the landing page listing the three demo brand logins plus the Admin login. Sign in with any account from [Demo accounts](#7-demo-accounts).

The database is also reachable from your local machine at `localhost:5432` (user `crm`, password `crm_password`, database `dealership_crm`) for pgAdmin/DBeaver/psql. If port 5432 is already used by a local Postgres, change the mapping to `"5433:5432"` and connect on 5433.

Run detached with `docker compose up --build -d`; view logs with `docker compose logs -f app`; stop with `docker compose down` (data is kept — see [Troubleshooting](#17-troubleshooting) to wipe it).

### Starting EMPTY (no demo data) — the real first-run process

1. Edit `docker-compose.yml` → set `SEED_DEMO: "false"`.
2. `docker compose up --build`
3. Open http://localhost:3000 — you are redirected to **`/setup`**.
4. Fill in the initial Admin (name, mobile, email, password) and the business profile (dealership name, legal name, contacts, WhatsApp, address, city, state, PIN, GST, PAN, logo URL, website, financial-year start month). Currency INR, date format DD/MM/YYYY and timezone Asia/Kolkata are fixed defaults per spec.
5. Submit → you are redirected to **`/admin/login`**. Sign in with the Admin account you just created (Employee ID `EMP-0001`).
6. Continue with [Process guide 10.2](#102-create-a-brand-workspace) to create your first brand.

---

## 5. Installation B — Local development (no Docker)

### Step 1 — PostgreSQL

Any local Postgres works. Example (Ubuntu):

```bash
sudo apt-get install postgresql
sudo -u postgres psql -c "CREATE USER crm WITH PASSWORD 'crm_password';"
sudo -u postgres psql -c "CREATE DATABASE dealership_crm OWNER crm;"
```

macOS (Homebrew): `brew install postgresql@16 && brew services start postgresql@16`, then create the user/db the same way.

### Step 2 — Configure environment

```bash
cp .env.example .env
# edit .env → DATABASE_URL=postgres://crm:crm_password@localhost:5432/dealership_crm
```

### Step 3 — Install, migrate, seed, run

```bash
npm install
npm run db:migrate     # applies ./drizzle migrations (retries until DB is up)
npm run db:seed        # optional demo data; skips itself if data already exists
npm run dev            # development server → http://localhost:3000
```

Production mode locally: `npm run build && npm start`.

---

## 6. Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `DATABASE_URL` | — (required) | PostgreSQL connection string. Docker Compose sets `postgres://crm:crm_password@db:5432/dealership_crm` for the app container. |
| `SESSION_HOURS` | `8` | Server-side session lifetime; inactive sessions expire automatically (sliding activity timestamp is recorded). |
| `SEED_DEMO` | `true` | Set `false` to skip demo seeding and use the `/setup` first-run flow. Seeding is idempotent either way. |
| `APP_SECRET` | — | Reserved for future signed features; sessions themselves are DB-backed tokens. |

All are set in `docker-compose.yml` for Docker, or `.env` for local runs (see `.env.example`).

---

## 7. Demo accounts

Seeded when `SEED_DEMO=true` (default). Email **or Employee ID** works as the login.

| Role | Login | Password | Login page |
|---|---|---|---|
| Global Admin | `admin@abcmotors.in` (EMP-0001) | `Admin@123` | `/admin/login` (also works on any brand login) |
| Bajaj Sales Person | `ravi@abcmotors.in` (EMP-0002) | `Pass@123` | `/bajaj/login` |
| Honda Sales Person | `priya@abcmotors.in` (EMP-0003) | `Pass@123` | `/honda/login` |
| Service Advisor (Bajaj + Honda) | `sandeep@abcmotors.in` (EMP-0004) | `Pass@123` | `/bajaj/login` or `/honda/login` |
| TVS Sales Person | `neha@abcmotors.in` (EMP-0005) | `Pass@123` | `/tvs/login` |

Demo data also includes 3 brands with Bajaj/Honda/TVS templates, models/variants/colours/finance companies per brand, 10 vehicles in stock, 3 enquiries, and 1 finalized sale (Pulsar 150 sold by Ravi — visible in `/admin/reports` with full attribution).

> Try the isolation yourself: log in as Ravi and open `/honda/dashboard` — you are redirected back with "You are not assigned to this brand".

---

## 8. URL map

**Global**

| URL | Purpose |
|---|---|
| `/` | Landing: lists active brand logins + Admin login (redirects to `/setup` on first run) |
| `/setup` | First-run business + initial Admin creation |
| `/admin/login` | Global Admin login |
| `/admin/dashboard` | Consolidated dashboard (all/assigned brands) |
| `/admin/business` | Business profile |
| `/admin/brands`, `/admin/brands/new` | Brand workspaces list / creation |
| `/admin/users` | User management + brand assignments |
| `/admin/reports` | Sold-vehicle report, filters, attribution correction, sale reversal, exports |
| `/admin/audit-logs` | Audit trail |
| `/api/export?brands=all\|slug1,slug2&…filters` | Excel download (auth + brand-access enforced) |

**Per brand** (replace `{slug}` — e.g. `bajaj`)

| URL | Purpose |
|---|---|
| `/{slug}/login` | Brand-themed login (logo, accent colour, business + brand phone) |
| `/{slug}/dashboard` | Role-specific dashboard |
| `/{slug}/stock`, `/stock/new`, `/stock/import`, `/stock/{id}/edit` | Stock list / add / Excel import / audited edit |
| `/{slug}/enquiries`, `/enquiries/new`, `/enquiries/{id}` | Enquiries list / create / detail + timeline |
| `/{slug}/sales`, `/sales/new` | Sales list / conversion wizard |
| `/{slug}/customers` | Business-level customers with brand-scoped history |
| `/{slug}/service`, `/service/job-cards`, `/service/job-cards/{id}` | Vehicle search / job-card list / job-card detail |
| `/{slug}/reports` | On-screen report from the brand template + export/print |
| `/{slug}/settings` | Brand masters (models, variants, colours, finance companies) — Admin |
| `/{slug}/workflow` | Workflow + report-layout editor — Admin |

Reserved slugs (cannot be brand names): `admin`, `api`, `setup`, `login`, `logout`, `forgot`, `_next`, `assets`, `favicon.ico`.

---

## 9. Roles & permissions

| Capability | Admin | Sales Person | Service Advisor |
|---|:---:|:---:|:---:|
| Business details, brand creation, workflow config | ✅ (GLOBAL scope for business/brands) | ❌ | ❌ |
| Create users, assign brands, reset passwords | ✅ | ❌ | ❌ |
| Add / edit / import stock, edit purchase details | ✅ | ❌ | ❌ |
| See purchase amount & margin (UI **and** exports) | ✅ | ❌ | ❌ |
| Create enquiries, follow-ups, status updates | ✅ | ✅ (own enquiries) | ❌ |
| Reserve vehicle, finalize sale | ✅ | ✅ (if sales right enabled) | ❌ |
| Release a reservation | ✅ (any) | ✅ (own only) | ❌ |
| View sales | ✅ (all) | ✅ (own only) | ❌ |
| Change sold-by after finalization / reverse sale | ✅ (reason mandatory, audited) | ❌ | ❌ |
| Search sold vehicles, job cards, items, deliver + invoice | ✅ | ❌ | ✅ |
| Delete a closed job card / finalized sale | ❌ (soft states only) | ❌ | ❌ |
| Access an unassigned brand | GLOBAL admins: all; scoped admins: assigned only | ❌ | ❌ |

Every rule above is enforced in the backend guards/actions, not just hidden in the UI.

---

## 10. Process guides

### 10.1 First-run setup
Covered in [Installation A](#4-installation-a--docker-recommended) ("Starting EMPTY"). After setup the business name and phone appear on every login page, dashboard header, job card and report.

### 10.2 Create a brand workspace
`/admin/brands/new` → fill brand name, **code** (e.g. `BAJ`), **slug** (lowercase letters/numbers/hyphens; reserved paths rejected; must be unique), optional logo URL, contacts, accent colour, and the four number prefixes (auto-defaulted from the code). Choose the starting workflow:

- **Default dealership workflow** — full standard status lists.
- **Blank** — minimal stages, build your own.
- **Bajaj template** — "Purchase Bill" intake + the exact Bajaj Excel layout.
- **Honda template** — "Challan" intake, manufacturing date required + the exact Honda Excel layout.
- **TVS template** — default workflow with a generic configurable report layout.
- **Copy from another brand** — clones that brand's stages, settings and report columns.

Saving instantly provisions `/{slug}/login`, dashboard, all modules, workflow and report template. Deactivate/reactivate any brand from `/admin/brands` — deactivation blocks logins but keeps every record.

### 10.3 Create users & assign brands
`/admin/users` → create with Employee ID, contacts, password, role, joining date, sales-right toggle, and tick the assigned brands. For an Admin choose the access scope (GLOBAL vs selected brands). Manage per user: activate/deactivate, reset password, change brand assignments — all audited. A brand-scoped Admin can only grant brands within their own scope and cannot create GLOBAL admins.

### 10.4 Manage brand masters
`/{slug}/settings` (Admin): add models (with category/fuel), variants (linked to a model), colours and finance companies. Everything is per-brand — Bajaj models never appear in Honda. Disable instead of delete (soft state); disabled entries stop appearing in forms but history stays intact. The Excel import also auto-creates missing models/colours for that brand.

### 10.5 Configure the per-brand workflow
`/{slug}/workflow` (Admin): edit — one entry per line — enquiry statuses (must include `Won/Sold` and `Lost`), service statuses (must include `Delivered`), lost reasons, enquiry sources and service types; set the stock-intake document label (e.g. *Challan*) and toggles (purchase amount required, manufacturing date required, approval flags, VIN/engine validation) plus sale-workflow flags. Changes apply to **this brand only** and are audit-logged.

### 10.6 Add stock (single entry)
`/{slug}/stock/new` (Admin). The form adapts to the brand's intake config (doc label, which fields are mandatory). VIN and engine number are uppercased and must be globally unique — duplicates are rejected with a clear message. New vehicles start as **IN-STOCK**.

### 10.7 Bulk import stock from Excel
`/{slug}/stock/import` (Admin):

1. Upload an `.xlsx` (first sheet, headers in row 1).
2. Headers are auto-mapped. Recognized (case-insensitive): `PURCHASE BILL NO` / `CHALLAN NO` / `BILL NO`, `PURCHASE DATE` / `CHALLAN DATE`, `PURCHASE RATE` / `PURCHASE AMOUNT`, `VIN NO` / `VIN` / `CHASSIS NO`, `ENGINE NO`, `MODEL`, `VARIANT`, `COLOR` / `COLOUR`, `MANUFACTURING DATE` / `MFG DATE`, `REMARKS`. Unrecognized columns are ignored and shown as such.
3. A preview lists every row as **valid** or **invalid** with reasons: missing VIN/engine/model, duplicate VIN/engine *within the file*, VIN/engine *already in the database*, bad dates (use DD/MM/YYYY), non-numeric amounts, and brand-required fields (e.g. Honda's manufacturing date).
4. Click **Import N valid rows** — invalid rows are skipped, existing stock is **never overwritten**. Fix rejected rows in Excel and re-upload; already-imported rows will simply be flagged as duplicates.

Example sheet:

| PURCHASE BILL NO | PURCHASE DATE | VIN NO | ENGINE NO | MODEL | COLOR | PURCHASE RATE |
|---|---|---|---|---|---|---|
| PB-1005 | 12/08/2026 | MD2A11CX0PWB10099 | DHGBPB10099 | Pulsar 150 | Black | 98500 |

### 10.8 Enquiry lifecycle
`/{slug}/enquiries/new`: customer details, source (from brand config), interested model/variant/colour, budget, cash/finance, exchange, expected date, next follow-up. Numbering is automatic (`BAJ-ENQ-2026-0001`). Sales Persons are auto-assigned to their own enquiries and can update only their own; Admin can update any. On the detail page add follow-up notes, set the next follow-up date and move the status through **this brand's** configured stages — choosing **Lost** requires a lost reason. Every note and status change is recorded in the timeline with user + timestamp.

### 10.9 Convert an enquiry to a sale (the wizard)
`/{slug}/sales/new` (or "Convert to sale" on an enquiry):

1. **Select enquiry** — open enquiries of this brand (Sales see their own).
2. **Allocate vehicle** — only **IN-STOCK** vehicles of this brand, pre-filtered to the interested model (toggle "Show all models"); shows VIN, engine, colour and stock age. Purchase rate is visible to Admin only. Click **Reserve & continue** → inside a transaction the vehicle flips IN-STOCK → **RESERVED** with a conditional update, so if two users race for the same VIN exactly one succeeds; a reservation record stores who/when/for-which-enquiry.
3. **Sale details & finalize** — VIN/engine are locked (copied from stock, not typed). Enter sale date, invoice no (blank = auto `BAJ-INV-2026-…`), bill amount, payment mode (Cash / Finance / Mixed — finance modes require amount + company), booking amount, discount, registration, insurance, delivery date. **Finalize** runs one database transaction: sale created with `sold_by_user_id` + name + employee id, stock → **SOLD** with denormalized customer/sale-date/invoice/bill/finance fields, enquiry → **Won/Sold**, customer upserted into the business-level master by mobile, reservation cleared, audit log + notification written. The vehicle disappears from available stock immediately and the same VIN can never be sold twice.

### 10.10 Release a reservation
On step 3 of the wizard, **Release this reservation** returns the vehicle to IN-STOCK. A Sales Person can release only their own reservation; Admin can release any. Audited.

### 10.11 Correct sold-by attribution (Admin)
`/admin/reports` → expand **Correct / Reverse** on the sale → pick the correct employee and enter a **mandatory reason** → both the sale and the stock record update, and the audit log stores the previous and new employee plus the reason. Sales Persons can never change attribution.

### 10.12 Reverse a sale (Admin)
Same panel → enter a **mandatory reason** → in one transaction the sale is flagged reversed, the vehicle returns to **IN-STOCK** with all sale fields cleared, and the enquiry returns to *Interested*. Fully audited. (This is also the only way a SOLD vehicle can leave the SOLD state — the stock edit page intentionally refuses to.)

### 10.13 Service process
`/{slug}/service`: search **sold** vehicles of this brand by customer name, mobile, VIN, engine, registration or invoice number. On a result, create a job card (service type from brand config, odometer, complaints, inspection notes, estimate, promised date, technician) — numbered `BAJ-JC-2026-0001`. On `/service/job-cards` move cards through **this brand's** service statuses; on the detail page add labour/spare-part line items (qty × rate auto-amount), then **Mark Delivered**: enter discount + tax, next-service date/km and delivery notes — the final amount is computed, an invoice number is issued automatically, and the card locks (closed job cards can't be edited or deleted). Sales Persons cannot access service actions.

### 10.14 Reports & Excel exports
- `/{slug}/reports`: on-screen report rendered from the brand's stored template with status and purchase/sale date-range filters; columns flagged admin-only (purchase amount, difference) are hidden from non-admin roles. **Excel export** downloads the same data with the exact stored worksheet name and headings. Use the browser's Print for a paper/PDF copy (print styles strip navigation).
- **Bajaj** worksheet `BAJAJ`, columns exactly: S.NO, PURCHASE BILL NO, PURCHASE DATE, VIN NO, ENGINE NO, MODEL, COLOR, STOCK, PURCHASE RATE, SALE DATE, CUSTOMER NAME, BILL NO, BILL AMOUNT, FINANCE AMOUNT, FINANCE COMPANY.
- **Honda** worksheet `HONDA`, columns exactly: S.NO, CHALLAN NO, CHALLAN DATE, PURCHASE AMOUNT, VIN NO, ENGINE NO, MODEL, COLOUR, MANUFACTURING DATE, STOCK, INVOICE NO, CUSTOMER NAME, BILL AMOUNT, SALE DATE, LOAN AMOUNT, LOAN COMPANY, **DIFFRENCE** (heading kept misspelled for Excel compatibility; the web UI shows "Difference"; value = Bill Amount − Purchase Amount, always computed).
- **TVS / future brands**: `/{slug}/workflow` → *Report layout* — add columns from the source-field registry (choose heading, format TEXT/DATE/AMOUNT/CALC), reorder with ↑/↓, delete with ✕; admin-only fields inherit their restriction automatically. Layouts can also be copied wholesale at brand creation.
- **Multi-brand**: `/admin/reports` → *Export ALL brands* produces one workbook with one worksheet per brand (BAJAJ, HONDA, TVS, …), each using its own layout. Per-brand buttons export a single brand. The `/api/export` endpoint enforces login and brand assignment (non-assigned brands return 403).

### 10.15 Audit logs
`/admin/audit-logs`, filterable by module. Records every login failure, business update, brand create/toggle, user change, stock create/edit/import, VIN / engine / purchase-amount change, allocation, reservation release, sale finalization, attribution correction, sale reversal, workflow change and job-card closure — with previous/new values, reason, IP and timestamp.

### 10.16 Deactivate a brand or user
Brands: `/admin/brands` → Deactivate (logins blocked, data intact, reactivate anytime). Users: `/admin/users` → Manage → Deactivate (sessions become invalid on next request). Nothing is ever hard-deleted.

### 10.17 Password reset
Admin-driven: `/admin/users` → Manage → enter a new password → Reset (audited). The login pages direct users to contact the Admin.

---

## 11. Numbering formats

Per brand, per document type, per calendar year, issued atomically inside the same transaction as the document:

```
{PREFIX}-{YEAR}-{0001}
BAJ-ENQ-2026-0001   BAJ-SAL-2026-0001   BAJ-INV-2026-0001   BAJ-JC-2026-0001
HON-ENQ-2026-0001   TVS-SAL-2026-0001   …
```

Prefixes are set per brand at creation (default `{CODE}-ENQ` etc.); sequences reset each year automatically.

---

## 12. Database & migrations

- Schema: `src/db/schema.ts` — all 27 tables (businesses, business_settings, brands, brand_settings, roles, users, user_brand_assignments, sessions, vehicle_models, vehicle_variants, colours, finance_companies, customers, stock_vehicles, enquiries, enquiry_followups, vehicle_reservations, sales, sale_finance_details, service_appointments, service_job_cards, service_job_items, workflow_definitions, workflow_stages, report_templates, report_template_columns, notifications, audit_logs, numbering_sequences) with unique constraints (VIN, engine no, brand slug, business+mobile, business+employeeId, document numbers) and the spec-required indexes.
- Migrations live in `./drizzle` as plain SQL. **Apply:** `npm run db:migrate` (retries until the DB is reachable — the Docker entrypoint runs it automatically). **Create a new one after editing the schema:** `npm run db:generate`, commit the new file, redeploy.
- Seed: `npm run db:seed` — safe to run repeatedly.

---

## 13. Running tests

```bash
npm test
```

Vitest unit tests cover brand-slug validation (incl. reserved paths), the numbering format, the Honda difference calculation and INR/DD-MM-YYYY formatting. The delivered build was additionally verified end-to-end against a live PostgreSQL: every page as Admin (all 200), cross-brand access redirects for a Sales Person, export auth (401 unauthenticated / 403 unassigned brand), exact Excel headers per brand, admin-only column stripping, and a concurrent double-reservation test (exactly one winner).

---

## 14. Command cheat sheet

| Command | What it does |
|---|---|
| `docker compose up --build` | Build + run the full stack (add `-d` for background) |
| `docker compose logs -f app` | Tail application logs |
| `docker compose down` | Stop (keeps DB volume) |
| `docker compose down -v` | Stop **and wipe all data** |
| `docker compose exec db psql -U crm dealership_crm` | Open a psql shell |
| `npm run dev` / `npm run build && npm start` | Local dev / production server |
| `npm run db:migrate` / `db:generate` / `db:seed` | Apply / create migrations, seed |
| `npm test` | Unit tests |

---

## 15. Backup & restore

```bash
# Backup (Docker)
docker compose exec db pg_dump -U crm dealership_crm > backup-$(date +%F).sql

# Restore into a fresh stack
docker compose down -v && docker compose up -d db
cat backup-2026-08-16.sql | docker compose exec -T db psql -U crm dealership_crm
docker compose up -d app
```

Schedule the dump with cron in production; the `dbdata` volume can also be snapshotted at the infrastructure level.

---

## 16. Production deployment

1. **Server:** any Linux host with Docker. Copy the project, set `SEED_DEMO: "false"` and a **strong DB password** in `docker-compose.yml` (change both the `db` env and `DATABASE_URL`), then `docker compose up --build -d`.
2. **HTTPS / domain:** put a reverse proxy in front of port 3000. Example Caddyfile:
   ```
   crm.yourdealership.in {
       reverse_proxy localhost:3000
   }
   ```
   (Nginx works equally well; forward `X-Forwarded-For` so audit-log IPs are correct.)
3. **First run:** visit `/setup`, create the business + Admin, create brands and users.
4. **Managed DB (optional):** point `DATABASE_URL` at RDS/Cloud SQL/etc. and remove the `db` service.
5. **Sessions:** tune `SESSION_HOURS`; users are auto-logged-out after expiry.
6. **Scaling:** the app is stateless except the in-memory login rate limiter — move that to Postgres/Redis before running multiple replicas behind a load balancer.
7. **Updates:** pull new code → `docker compose up --build -d` (migrations apply automatically on start). Take a DB backup first.

---

## 17. Troubleshooting

| Symptom | Fix |
|---|---|
| `port 3000 already in use` | Change the mapping in `docker-compose.yml`, e.g. `"8080:3000"`. |
| App logs `DB not ready (attempt …)` forever | DB container unhealthy — `docker compose logs db`; usually a leftover volume with a different password → `docker compose down -v` and start fresh. |
| `password authentication failed` locally | `.env` `DATABASE_URL` doesn't match the role you created in Postgres. |
| Landing page redirects to `/setup` but I want demo data | You started with `SEED_DEMO=false` on an empty DB. Either complete setup, or set it back to `true` and restart with an empty volume (`docker compose down -v`). |
| "Too many failed attempts" at login | Rate limiter: wait ~10 minutes (or restart the app container in dev). |
| Excel import marks every row invalid | Check headers match the recognized names (10.7) and dates are DD/MM/YYYY; the preview lists the exact reason per row. |
| Brand login says "not assigned to this brand" | Correct behaviour — an Admin must assign that brand at `/admin/users`. |
| I edited the schema and queries fail | Run `npm run db:generate` then `npm run db:migrate` (Docker: rebuild; migrations run on start). |
| Reset absolutely everything | `docker compose down -v && docker compose up --build`. |
| Slug rejected at brand creation | Lowercase `a-z0-9-` only; `admin/api/setup/login/...` are reserved; slugs must be unique. |

---

## 18. Security model

Hashed passwords (bcrypt) · server-side sessions (random 256-bit token in an httpOnly, SameSite=Lax cookie, DB-backed, sliding expiry) · login rate limiting (5 failures → 10-minute lock per login+IP) with failed attempts written to the audit log · backend RBAC and brand-assignment checks on **every** page load and server action (`brand_id` is resolved server-side from the slug and can never be supplied by the client) · database transactions + conditional updates for reservation and finalization (no double allocation, no double sale, safe against duplicate submissions) · purchase amount and margin restricted to Admin in queries, UI and exports · soft deletion only · complete audit trail with IPs.

---

## 19. Known limitations

- **PDF** output is via the browser's print dialog (print-optimized pages) rather than server-generated files.
- **Import mapping** is automatic by header name; there is no drag-to-remap UI — rename headers in Excel if a column isn't recognized.
- **Workflow editor** uses ordered text lists + checkboxes (no drag-and-drop); the stock/sale *approval* flags are stored and displayed but no approval-queue screen exists yet.
- **Password reset** is Admin-performed; there is no email/OTP flow (no SMTP dependency).
- **Login rate limiting** is per-instance in-memory — externalize for multi-replica deployments.
- **Logos** are referenced by URL; there is no file-upload storage.
- Service **appointments** exist in the schema and feed the advisor dashboard, but day-to-day flow centres on job cards.

---

## 20. Project structure

```
dealership-crm/
├── docker-compose.yml          # postgres + app, healthchecks, volumes
├── Dockerfile                  # build → migrate → seed → serve
├── .env.example                # local env template
├── drizzle/                    # generated SQL migrations (+ journal)
├── scripts/migrate.ts          # migration runner with DB wait-retry
├── vitest.config.ts
└── src/
    ├── db/
    │   ├── schema.ts           # all tables, enums, indexes
    │   ├── index.ts            # drizzle client (pooled)
    │   └── seed.ts             # idempotent demo data (SEED_DEMO guard)
    ├── lib/
    │   ├── auth.ts             # sessions, hashing, rate limiting
    │   ├── guard.ts            # requireAdmin / requireBrandAccess / role asserts
    │   ├── numbering.ts        # atomic per-brand sequences
    │   ├── audit.ts            # audit-log writer
    │   ├── defaults.ts         # workflow templates + Bajaj/Honda/generic layouts + field registry
    │   ├── reports.ts          # report row fetch + template resolution + Excel builder
    │   ├── util.ts             # slug/date/money helpers (unit-tested)
    │   └── actions/            # server actions: auth, admin, stock, enquiry, sale, service, settings
    ├── components/Msg.tsx      # error/success banner
    └── app/
        ├── page.tsx, setup/, api/export/
        ├── admin/              # login + (app)/ dashboard, business, brands(+new), users, reports, audit-logs
        └── [brandSlug]/        # login + (app)/ dashboard, stock(+new/import/edit), enquiries(+new/[id]),
                                #   sales(+new wizard), customers, service(+job-cards/[id]), reports, settings, workflow
```
