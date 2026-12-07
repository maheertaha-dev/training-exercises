# Week 1 — Day 2: Database Schema Design — AutoCare

Relational database for **AutoCare**, a multi-branch vehicle service company. It tracks customers, vehicles, bookings, workshop jobs, services, spare parts, invoices and instalment payments. Target: **MySQL 8.0.16+**.

## Submission contents

| Deliverable | File |
|---|---|
| ERD (cardinality and optionality) | [`erd.png`](erd.png) (image), [`erd.md`](erd.md) (Mermaid, renders on GitHub, with a relationship summary) and [`erd.dbml`](erd.dbml) (dbdiagram.io source) |
| Data dictionary | [`data_dictionary.md`](data_dictionary.md) |
| Schema: tables, constraints, triggers, view | [`sql/01_schema.sql`](sql/01_schema.sql) |
| Sample data | [`sql/02_sample_data.sql`](sql/02_sample_data.sql) |
| Queries (a)–(e) | [`sql/03_queries.sql`](sql/03_queries.sql) |
| Edge-case test suite (60 automated checks) | [`sql/04_edge_case_tests.sql`](sql/04_edge_case_tests.sql) |
| Design explanation | this README |

### How to run

```bash
mysql -u root -p < sql/01_schema.sql                     # creates database `autocare`
mysql -u root -p autocare < sql/02_sample_data.sql
mysql -u root -p -t autocare < sql/03_queries.sql
mysql -u root -p -t autocare < sql/04_edge_case_tests.sql  # expect: 60 passed, 0 failed
```

`01_schema.sql` drops and recreates the database, so you can re-run all four files at any time.

---

## 1. Entities

| Entity | Table | Why it is a separate entity |
|---|---|---|
| Customer | `customers` | Owns vehicles and pays invoices |
| Vehicle | `vehicles` | Has its own identity (registration number) and a long service history |
| Branch | `branches` | Bookings, jobs and technicians all belong to a branch; needed for branch performance |
| Technician | `technicians` | Assigned to individual services; belongs to one branch |
| Service (catalogue) | `service_catalog` | Reusable list of services with a code and current standard price |
| Part (catalogue) | `parts` | Shared catalogue with unique part codes and current prices |
| Booking | `bookings` | A planned visit. It can exist without a job (cancelled, upcoming, no-show) |
| Job | `jobs` | The actual workshop visit. It can exist without a booking (walk-in) |
| Job service line | `job_services` | Resolves the **M:N** job ↔ service relationship; holds the technician and the price charged |
| Job part line | `job_parts` | Resolves the **M:N** job ↔ part relationship; holds the quantity and the price charged |
| Invoice | `invoices` | The bill for one completed job |
| Payment | `payments` | One instalment; an invoice can have many |

## 2. Relationships (full diagram in [`erd.md`](erd.md))

![AutoCare ERD](erd.png)

```
customers 1──N vehicles                branches 1──N technicians
customers 1──N bookings N──1 vehicles  branches 1──N bookings
customers 1──N jobs     N──1 vehicles  branches 1──N jobs
bookings  0..1 ── 0..1 jobs            (optional on BOTH sides: walk-ins, cancellations)
jobs      M──N service_catalog  via job_services   (technician 0..1 per line)
jobs      M──N parts            via job_parts      (with quantity)
jobs      1 ── 0..1 invoices
invoices  1──N payments                (0 payments = unpaid)
```

- **One-to-one:** booking ↔ job, and job ↔ invoice.
- **One-to-many:** customer → vehicles, branch → technicians, invoice → payments, and others.
- **Many-to-many:** job ↔ services and job ↔ parts.

---

## 3. Key design decisions

### 3.1 Historical prices: price snapshots

The catalogue tables hold only the **current** price (`service_catalog.standard_price`, `parts.unit_price`). When a service or part is added to a job, its price is **copied** into the line:

- `job_services.price_charged`
- `job_parts.unit_price_charged`

```sql
INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 1, service_id, 1, 1, standard_price FROM service_catalog WHERE service_code = 'OIL_CHANGE';
```

Invoices are always calculated from these snapshots, never from the catalogue. When the oil change later goes from 2,000 to 2,500, Ali's invoice still shows **4,600**. The last query in `03_queries.sql` demonstrates this:

```
Oil change: catalogue now      2500.00
Oil change: charged on job 1   2000.00
INV-2026-0001 total            4600.00
```

The snapshot also lets a workshop charge a different price on a single job when it needs to (for example a goodwill price) without touching the catalogue.

### 3.2 "The vehicle must belong to the customer": composite foreign keys

A plain FK on `vehicle_id` only proves the vehicle *exists*. To prove it belongs to the right customer:

1. `vehicles` gets a `UNIQUE (vehicle_id, customer_id)` key.
2. `bookings` and `jobs` reference it with a **two-column** FK: `FOREIGN KEY (vehicle_id, customer_id) REFERENCES vehicles (vehicle_id, customer_id)`.

If someone books Ali's Corolla under Sara's customer id, the pair `(1, 2)` does not exist in `vehicles` and MySQL rejects the row. No trigger and no application code is needed.

The same technique enforces two more rules:

| Rule | Composite FK |
|---|---|
| A job opened from a booking must have the **same customer, vehicle and branch** | `jobs (booking_id, customer_id, vehicle_id, branch_id)` → `bookings (…)`. For a walk-in `booking_id` is NULL, and MySQL skips a composite FK when any column is NULL. That is exactly the "optional booking" behaviour we want. |
| A service's technician must work **at that job's branch** | `job_services (job_id, branch_id)` → `jobs (job_id, branch_id)` **and** `job_services (technician_id, branch_id)` → `technicians (technician_id, branch_id)`. Both share the same `branch_id` column, so the technician's branch is forced to equal the job's branch. An unassigned service (`technician_id` NULL) is allowed. |

### 3.3 Bookings and jobs

| Requirement | How |
|---|---|
| Walk-ins are accepted | `jobs.booking_id` is NULLable |
| A booking leads to **at most one** job | `UNIQUE (jobs.booking_id)`. MySQL allows many NULLs in a unique column, so walk-ins are unaffected |
| A **cancelled** booking can't lead to a job | Trigger `trg_jobs_bi` / `trg_jobs_bu` (a CHECK can't look at another table) |
| A booking with a job can't then be cancelled | Trigger `trg_bookings_bu` |
| A cancelled booking can't be re-activated | Trigger `trg_bookings_bu`; the customer makes a new booking instead |
| Status tracking | `ENUM('scheduled','cancelled','attended')`. Opening a job automatically sets the booking to `attended` (`trg_jobs_ai`) |

### 3.4 Invoices and payments

- **One invoice per job:** `UNIQUE (invoices.job_id)`.
- **Only completed jobs** with at least one line can be invoiced (`trg_invoices_bi`).
- **Totals are calculated, never typed in.** The trigger sums the job's snapshot lines into `services_total` and `parts_total`; `total_amount` is a generated column. An invoice can therefore never disagree with its job.
- Once a job is completed, its lines are **frozen** (`trg_job_services_*`, `trg_job_parts_*`). Once it is invoiced, the job itself is frozen (`trg_jobs_bu`). This guarantees the invoice still matches the job lines years later.
- **Payment status is derived, not stored.** `v_invoice_balances` computes `amount_paid`, `balance_due` and `payment_status` (`unpaid` / `partially_paid` / `paid`) from the `payments` table. A stored "status" column could drift out of sync; a derived one cannot.
- **Overpayment** is blocked by `trg_payments_bi`. It locks the invoice row (`SELECT … FOR UPDATE`) and then checks `already paid + new amount ≤ total`. The lock matters when two cashiers record payments at the same moment: the second waits for the first to commit, then sees the updated sum. I tested this with two concurrent sessions, and the second payment was correctly rejected.
- No refunds, tax or discounts, as the brief specifies. Payments are an **append-only ledger**, and update/delete are blocked.

### 3.5 Controlled redundancy (and why it is safe)

Three columns could, in theory, be looked up instead of stored. Each one is kept on purpose, and the database guarantees it can't become inconsistent:

| Column | Why it is stored | Why it can't go wrong |
|---|---|---|
| `bookings.customer_id`, `jobs.customer_id` | The brief explicitly says "the vehicle must belong to the **associated customer**". It also records who was served and billed for that visit. | Composite FK to `vehicles (vehicle_id, customer_id)` |
| `job_services.branch_id` | Needed so the technician FK can check the branch | Composite FK to `jobs (job_id, branch_id)` |
| `invoices.services_total`, `parts_total` | An issued invoice is a legal document and must be frozen at issue time | Calculated by trigger; job lines are frozen once the job completes; invoices are immutable |

---

## 4. Normalization (up to 3NF)

**1NF: atomic values, no repeating groups.**
Every column holds one value. A job's services and parts are *not* stored as a list like `"oil change, brake inspection"`, or as repeating columns like `service1, service2, service3`. Each one is a separate row in `job_services` / `job_parts`. Every table has a primary key.

**2NF: no partial dependency on part of a composite key.**
Only the junction tables have composite keys:

- `job_services` has PK `(job_id, service_id)`. `price_charged` and `technician_id` describe *this service on this job*, so they depend on the whole key. The service **name** depends only on `service_id`, so it is **not** stored here; it lives in `service_catalog`.
- `job_parts` has PK `(job_id, part_id)`. `quantity` and `unit_price_charged` depend on the whole key. The part name and code stay in `parts`.

`price_charged` may look like a copy of `standard_price`, but it is a **different fact**: "the price charged on this job" versus "today's list price". It is not a partial dependency.

**3NF: no transitive dependency (non-key → non-key).**

- Customer details (name, phone) are not repeated on vehicles, bookings, jobs or invoices. They are referenced by `customer_id`.
- Branch address is not stored on technicians or jobs.
- Payment totals and balances are **not** stored on invoices; they are derived in the view.
- `line_total` and `total_amount` are generated columns, computed by MySQL from columns in the same row, so they can never contradict their inputs.
- The deliberate exceptions are listed in §3.5. Each is protected by a constraint, so it cannot create an update anomaly.

---

## 5. Requirement traceability

| # | Requirement (from the brief) | Where / how |
|---|---|---|
| 1 | Customers with contact details | `customers` |
| 2 | A customer owns multiple vehicles | `vehicles.customer_id` (1:N); Ali has 2 in the sample data |
| 3 | Unique registration number, one owner, make/model/year | `UNIQUE (registration_no)`, `customer_id NOT NULL`, CHECK on year |
| 4 | Multiple branches with name and address | `branches`, `UNIQUE (name)` |
| 5 | A technician belongs to one branch | `technicians.branch_id NOT NULL` |
| 6 | Booking a vehicle at a branch, with date/time and status | `bookings.scheduled_at`, `status ENUM` |
| 7 | Walk-ins accepted | `jobs.booking_id` NULL (sample jobs 2, 3, 4) |
| 8 | A job at a branch, optionally linked to its booking | `jobs.branch_id`, `jobs.booking_id` |
| 9 | A job includes several services | `job_services` (M:N) |
| 10 | A service may be assigned to a technician **at that branch** | `technician_id` NULLable + composite FK (§3.2) |
| 11 | Job status and completion time | `jobs.status`, `completed_at` + CHECKs |
| 12 | Parts catalogue with unique codes and current prices | `parts`, `UNIQUE (part_code)` |
| 13 | Parts and quantities used per job; a part used in many jobs | `job_parts` (M:N with quantity) |
| 14 | A completed job generates one invoice for services and parts | `UNIQUE (invoices.job_id)`, `trg_invoices_bi` |
| 15 | Instalments by cash, card or bank transfer, with amount, date and method | `payments` (1:N), `method ENUM` |
| 16 | Unpaid / partially paid / fully paid | `v_invoice_balances.payment_status` (one of each in the sample data) |
| 17 | The vehicle on a booking/job belongs to the customer | Composite FKs (§3.2) |
| 18 | A booking leads to at most one job | `UNIQUE (jobs.booking_id)` |
| 19 | Cancelled bookings can't lead to jobs | Trigger (§3.3) |
| 20 | Service catalogue with unique code, name and standard price | `service_catalog` |
| 21 | Each service or part only once per job | PK `(job_id, service_id)` / `(job_id, part_id)` |
| 22 | Price changes don't affect history | Price snapshots (§3.1) |
| 23 | Quantity a positive whole number | `INT UNSIGNED` + `CHECK (quantity > 0)` (see §6 note) |
| 24 | Prices non-negative, payments positive | CHECK constraints |
| 25 | Total payments ≤ invoice total | Trigger with row lock (§3.4) |
| 26 | A vehicle has many jobs over time | `jobs.vehicle_id` (1:N), query (a) |
| 27 | An invoiced job can't be deleted | `fk_invoices_job ON DELETE RESTRICT` + invoices can't be deleted (§7) |
| 28 | PKR only, no tax/discounts/refunds | Single `DECIMAL(12,2)` amounts; payments `> 0` and immutable |
| 29 | Branch stock (optional) | Not implemented, as allowed. See §10 for how it would be added |

---

## 6. Where each business rule is enforced

| Layer | Used for | Examples |
|---|---|---|
| **Data type / ENUM** | Allowed values | `status`, `method`, `INT UNSIGNED` quantity |
| **NOT NULL / UNIQUE / PK** | Mandatory data, "only once" rules | Registration no., part code, one job per booking, one invoice per job, one line per service per job |
| **FOREIGN KEY (incl. composite)** | Relationships and cross-table consistency | Vehicle owned by customer; job matches booking; technician at job's branch; can't delete referenced history |
| **CHECK** | Rules about values **inside one row** | Prices ≥ 0, amount > 0, quantity > 0, year range, `completed_at` iff completed, `cancelled_at` iff cancelled |
| **Generated column** | Values that must equal a formula | `line_total`, `total_amount` |
| **Trigger** | Rules that need **another row or table**, or a running total | Cancelled booking → no job; only a completed job is invoiced; invoice totals; lines frozen after completion; payments ≤ total; immutable invoices and payments |
| **Transaction + row lock** | Rules that could be broken by two users at the same time | Payment sum (`FOR UPDATE` on the invoice); adding lines while invoicing (`FOR UPDATE` on the job) |

### Rules left to the application

These can't be expressed reliably as database constraints:

1. **Fractional quantities.** `INT UNSIGNED` guarantees the *stored* quantity is a whole number. However, MySQL silently **rounds** an input of `1.5` to `2` rather than rejecting it, so the API/UI must reject non-integer quantities. The test file demonstrates this.
2. **Booking dates in the future.** A CHECK can't call `NOW()`. The app should reject bookings in the past and outside branch opening hours.
3. **Double-booking / branch capacity.** For example, max N bookings per branch per hour. This is a scheduling policy, not a data-integrity rule.
4. **Workflow order of job status.** For example, `open → in_progress → completed`, and who may cancel. The DB only guarantees consistency (completion time, frozen lines, frozen invoiced jobs).
5. **Inactive records.** Don't offer inactive technicians, services, parts or branches for *new* work. They stay valid on old records, so this is a UI/API filter rather than a constraint.
6. **Invoice number format and sequence.** For example `INV-YYYY-NNNN`. Uniqueness is enforced by the DB; generating the next number is done by the app.
7. **Formats** of phone numbers, emails and registration numbers.
8. **Multi-step actions run in one transaction.** For example *complete job + create invoice*, or *open job from booking + add lines*. Either everything is saved or nothing is.

---

## 7. Delete strategy and preserving history

Principle: **business history is never hard-deleted.** Instead the system uses `RESTRICT`, soft delete, or status changes.

| Table | Strategy |
|---|---|
| customers, vehicles, branches, technicians, service_catalog, parts | `ON DELETE RESTRICT` from every child. Retire them with `is_active = FALSE` so they disappear from pick-lists but old jobs and invoices still show the correct names. Only records with **no** history can be physically deleted (e.g. a customer created by mistake). |
| bookings | Not deleted; set `status = 'cancelled'` (`cancelled_at` is recorded). A booking used by a job is protected by RESTRICT. |
| jobs | A job created by mistake **before invoicing** may be deleted; its lines go with it (`ON DELETE CASCADE` on `job_services`/`job_parts`, since lines have no meaning without their job). Normally use `status = 'cancelled'`. **An invoiced job can never be deleted:** `invoices.job_id` is `ON DELETE RESTRICT`, and invoices themselves can't be deleted. |
| job_services, job_parts | Editable only while the job is `open`/`in_progress`; frozen afterwards. |
| invoices | Never updated or deleted (triggers). A wrong invoice would be corrected with a credit note, which is out of scope since the brief has no refunds. |
| payments | Never updated or deleted. They form an append-only ledger, which is the standard accounting practice. |

All cascades and restrictions are also `ON UPDATE RESTRICT`. Surrogate keys never change, so there is no need to cascade key updates.

---

## 8. Indexes

InnoDB automatically indexes every PRIMARY KEY, UNIQUE key and FOREIGN KEY column. The extra indexes below are chosen for the required queries and the day-to-day lookups:

| Index | Supports |
|---|---|
| `vehicles.uq_vehicles_registration` (UNIQUE) | Query (a): find a vehicle by registration number |
| `jobs.idx_jobs_vehicle_history (vehicle_id, customer_id, opened_at)` | Query (a): a vehicle's jobs, already sorted by date. Also serves the composite FK |
| `job_services` PK `(job_id, service_id)`, `job_parts` PK `(job_id, part_id)` | Query (b): all lines of one job (`job_id` is the leftmost PK column) |
| `payments.idx_payments_invoice (invoice_id, paid_at)` | Query (c): sum payments per invoice; the overpayment trigger |
| `invoices.uq_invoices_job` (UNIQUE) | Query (c)/(a): join an invoice to its job |
| `jobs.idx_jobs_branch_status_completed (branch_id, status, completed_at)` | Query (d): completed jobs per branch in a date range. Query (d) uses `completed_at >= '2026-11-01' AND < '2026-12-01'`, not `MONTH(completed_at) = 11`, because wrapping a column in a function prevents index use |
| `job_services.idx_job_services_technician (technician_id, branch_id)` | Query (e): jobs of one technician. Also serves the composite FK |
| `bookings.idx_bookings_branch_time (branch_id, scheduled_at)` | The branch's daily booking diary |
| `customers.idx_customers_phone` | Front desk: find a customer by phone |
| `invoices.idx_invoices_issued_at`, `payments.idx_payments_paid_at` | Monthly revenue and collection reports |

I did not add an index on every column. Each index slows down inserts and updates, so only access paths that are actually used get one.

---

## 9. Sample data and test results

### Scenarios in `02_sample_data.sql`

| Scenario | Data | Result |
|---|---|---|
| **Example workflow** | Ali, Toyota Corolla `LEA-1234`, booked at Johar Town. Oil change 2,000 (Bilal) + brake inspection 1,000 (Kamran) + 2 × oil filter @ 800 | Invoice `INV-2026-0001` = **4,600**. Paid 3,000 card + 1,600 cash → **paid** |
| **Walk-in + unpaid invoice** | Sara, Suzuki Alto, DHA Phase 5, no booking | `INV-2026-0002` = 3,500 → **unpaid** |
| **Cancelled booking** | Usman, Honda Civic, Gulberg | Booking 2 `cancelled`, `cancelled_at` set; no job |
| Walk-in + partially paid | Usman returns as a walk-in | `INV-2026-0003` = 8,500, paid 5,000 → **partially_paid** |
| **Price change** | Oil change 2,000 → 2,500; oil filter 800 → 950 | Ali's invoice is still 4,600 |
| Job in progress | Hina, Kia Sportage; priced after the change; one service unassigned | Shows the *new* prices being snapshotted |
| Upcoming booking | Ali's 2nd car (Honda City) | `scheduled` |

### Query results (from `03_queries.sql`)

```
(c) invoice_no     customer     total     paid     balance  status
    INV-2026-0001  Ali Raza     4600.00   4600.00     0.00  paid
    INV-2026-0002  Sara Khan    3500.00      0.00  3500.00  unpaid
    INV-2026-0003  Usman Tariq  8500.00   5000.00  3500.00  partially_paid

(b) job 1: service BRAKE_INSP  Kamran Shah  1 x 1000.00 = 1000.00
           service OIL_CHANGE  Bilal Ahmed  1 x 2000.00 = 2000.00
           part    OF-001                   2 x  800.00 = 1600.00
```

### Edge-case suite (`04_edge_case_tests.sql`)

The suite makes 60 attempts to break the rules: wrong owner, wrong branch technician, a job from a cancelled booking, a second job for one booking, a duplicate service or part, quantity 0 or negative, negative prices, overpayment, deleting an invoiced job, editing an invoice or payment, invoicing an unfinished or empty job, and more.

Each attempt runs in its own transaction and is rolled back.

**Result: 60 passed, 0 failed.** Every bad statement is rejected with a clear message, such as `A cancelled booking cannot lead to a job` or `Payment exceeds the outstanding invoice balance`. The file also runs positive checks: an exact final payment is accepted, and a walk-in job can be completed and invoiced.

---

## 10. Assumptions and possible extensions

**Assumptions**

- One registered owner per vehicle, as the brief specifies. A booking/job customer must therefore be that owner.
- Currency is PKR only, with 2 decimal places. There is no tax, discount or refund.
- An invoice is issued only once the whole job is completed. One job always produces exactly one invoice.

**Easy extensions the design leaves room for**

- **Ownership transfer:** a `vehicle_ownerships (vehicle_id, customer_id, from_date, to_date)` table. Past jobs keep their own `customer_id`, so history stays correct.
- **Branch stock (optional in the brief):** a `branch_part_stock (branch_id, part_id, qty_on_hand)` table, decremented in the same transaction that inserts a `job_parts` row.
- **Price history:** `service_price_history` / `part_price_history` tables with effective dates, if management wants a record of catalogue changes. Invoices don't need it, because they already use snapshots.
- **Audit:** `created_by` / `updated_by` user columns once there is a `users` table.
