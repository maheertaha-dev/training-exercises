# AutoCare — Data Dictionary

Conventions used in every table:

- **Primary keys** are `INT UNSIGNED AUTO_INCREMENT` surrogate keys named `<entity>_id`. Natural identifiers (registration number, part code, invoice number) are kept as separate `UNIQUE` columns, so they can be corrected without rewriting foreign keys.
- **Money** is `DECIMAL(12,2)` (exact, never `FLOAT`), in PKR. The largest value is 9,999,999,999.99.
- **Timestamps** are `DATETIME`. `created_at` defaults to `CURRENT_TIMESTAMP`; `updated_at` also has `ON UPDATE CURRENT_TIMESTAMP`.
- **Soft delete:** `is_active BOOLEAN NOT NULL DEFAULT TRUE` on master data that is referenced by history.
- **Foreign keys** are `ON DELETE RESTRICT ON UPDATE RESTRICT` unless stated otherwise.
- **Key column:** PK = primary key, FK = foreign key, UK = unique key.

---

## 1. `customers`

A person who owns vehicles and is billed for work.

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| customer_id | INT UNSIGNED | NO | PK | auto | |
| full_name | VARCHAR(100) | NO | | | |
| phone | VARCHAR(20) | NO | index | | Not unique: family members can share a number |
| email | VARCHAR(150) | YES | UK | NULL | Unique when given; many customers may have none |
| address | VARCHAR(255) | YES | | NULL | |
| is_active | BOOLEAN | NO | | TRUE | Soft delete |
| created_at | DATETIME | NO | | CURRENT_TIMESTAMP | |
| updated_at | DATETIME | NO | | CURRENT_TIMESTAMP, auto-updated | |

## 2. `vehicles`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| vehicle_id | INT UNSIGNED | NO | PK | auto | |
| customer_id | INT UNSIGNED | NO | FK → customers | | The one registered owner |
| registration_no | VARCHAR(20) | NO | UK | | Case-insensitive unique (`LEA-1234` = `lea-1234`) |
| make | VARCHAR(50) | NO | | | e.g. Toyota |
| model | VARCHAR(50) | NO | | | e.g. Corolla |
| manufacture_year | SMALLINT UNSIGNED | NO | | | CHECK 1950–2100 |
| is_active | BOOLEAN | NO | | TRUE | Soft delete |
| created_at / updated_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

Extra key: **UNIQUE (vehicle_id, customer_id)**. It is the target of the composite FKs from `bookings` and `jobs` that enforce *"the vehicle must belong to the customer"*.

## 3. `branches`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| branch_id | INT UNSIGNED | NO | PK | auto | |
| name | VARCHAR(100) | NO | UK | | e.g. Johar Town |
| address | VARCHAR(255) | NO | | | |
| phone | VARCHAR(20) | YES | | NULL | |
| is_active | BOOLEAN | NO | | TRUE | Close a branch without losing history |
| created_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

## 4. `technicians`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| technician_id | INT UNSIGNED | NO | PK | auto | |
| branch_id | INT UNSIGNED | NO | FK → branches | | Exactly one branch |
| full_name | VARCHAR(100) | NO | | | |
| phone | VARCHAR(20) | NO | | | |
| email | VARCHAR(150) | YES | UK | NULL | |
| is_active | BOOLEAN | NO | | TRUE | Set FALSE when the technician leaves |
| created_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

Extra key: **UNIQUE (technician_id, branch_id)**. It is the target of the composite FK that enforces *"the technician works at the job's branch"*.

## 5. `service_catalog`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| service_id | INT UNSIGNED | NO | PK | auto | |
| service_code | VARCHAR(20) | NO | UK | | e.g. `OIL_CHANGE` |
| name | VARCHAR(100) | NO | | | |
| description | VARCHAR(255) | YES | | NULL | |
| standard_price | DECIMAL(12,2) | NO | | | CHECK ≥ 0. **Current** price only |
| is_active | BOOLEAN | NO | | TRUE | Retire a service instead of deleting it |
| created_at / updated_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

## 6. `parts`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| part_id | INT UNSIGNED | NO | PK | auto | |
| part_code | VARCHAR(30) | NO | UK | | e.g. `OF-001` |
| name | VARCHAR(100) | NO | | | |
| unit_price | DECIMAL(12,2) | NO | | | CHECK ≥ 0. **Current** price only |
| is_active | BOOLEAN | NO | | TRUE | |
| created_at / updated_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

## 7. `bookings`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| booking_id | INT UNSIGNED | NO | PK | auto | |
| customer_id | INT UNSIGNED | NO | FK (composite) | | |
| vehicle_id | INT UNSIGNED | NO | FK (composite) | | **(vehicle_id, customer_id) → vehicles**: the vehicle must belong to this customer |
| branch_id | INT UNSIGNED | NO | FK → branches | | |
| scheduled_at | DATETIME | NO | | | Date and time of the visit |
| status | ENUM('scheduled','cancelled','attended') | NO | | 'scheduled' | Becomes `attended` automatically when a job is opened |
| cancelled_at | DATETIME | YES | | NULL | CHECK: set **if and only if** status = cancelled (auto-filled) |
| notes | VARCHAR(255) | YES | | NULL | |
| created_at / updated_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

Extra keys:

- **UNIQUE (booking_id, customer_id, vehicle_id, branch_id)**: target of the composite FK from `jobs`.
- INDEX (branch_id, scheduled_at): the branch's daily diary.

## 8. `jobs`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| job_id | INT UNSIGNED | NO | PK | auto | |
| branch_id | INT UNSIGNED | NO | FK → branches | | |
| customer_id | INT UNSIGNED | NO | FK (composite) | | Customer served and billed for this visit |
| vehicle_id | INT UNSIGNED | NO | FK (composite) | | **(vehicle_id, customer_id) → vehicles** |
| booking_id | INT UNSIGNED | YES | UK, FK (composite) | NULL | NULL = walk-in. UNIQUE means 1 booking leads to at most 1 job. **(booking_id, customer_id, vehicle_id, branch_id) → bookings**, so the job must match its booking |
| status | ENUM('open','in_progress','completed','cancelled') | NO | | 'open' | |
| opened_at | DATETIME | NO | | CURRENT_TIMESTAMP | When the vehicle arrived |
| completed_at | DATETIME | YES | | NULL | CHECK: set **if and only if** status = completed, and ≥ opened_at (auto-filled on completion) |
| odometer_km | INT UNSIGNED | YES | | NULL | Useful for service history |
| notes | VARCHAR(255) | YES | | NULL | |
| created_at / updated_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

Extra keys:

- **UNIQUE (job_id, branch_id)**: target of the FK from `job_services`.
- INDEX (vehicle_id, customer_id, opened_at): service history.
- INDEX (branch_id, status, completed_at): monthly branch report.

## 9. `job_services` — junction: jobs ↔ service_catalog (M:N)

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| job_id | INT UNSIGNED | NO | PK, FK | | **(job_id, branch_id) → jobs**, ON DELETE CASCADE |
| service_id | INT UNSIGNED | NO | PK, FK → service_catalog | | PK (job_id, service_id): each service appears once per job |
| branch_id | INT UNSIGNED | NO | FK (composite) | | Must equal the job's branch (enforced by the FK above) |
| technician_id | INT UNSIGNED | YES | FK (composite) | NULL | NULL = not yet assigned. **(technician_id, branch_id) → technicians**: the technician must work at this branch |
| price_charged | DECIMAL(12,2) | NO | | | CHECK ≥ 0. **Snapshot** of the price at job time |
| notes | VARCHAR(255) | YES | | NULL | |
| created_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

## 10. `job_parts` — junction: jobs ↔ parts (M:N with quantity)

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| job_id | INT UNSIGNED | NO | PK, FK → jobs | | ON DELETE CASCADE |
| part_id | INT UNSIGNED | NO | PK, FK → parts | | PK (job_id, part_id): each part appears once per job |
| quantity | INT UNSIGNED | NO | | | CHECK > 0. Whole numbers only |
| unit_price_charged | DECIMAL(12,2) | NO | | | CHECK ≥ 0. **Snapshot** of the price at job time |
| line_total | DECIMAL(12,2) | (generated) | | | `GENERATED ALWAYS AS (quantity * unit_price_charged) STORED`; cannot be typed in |
| created_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

## 11. `invoices`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| invoice_id | INT UNSIGNED | NO | PK | auto | |
| invoice_no | VARCHAR(20) | NO | UK | | Human-facing number, e.g. `INV-2026-0001` |
| job_id | INT UNSIGNED | NO | UK, FK → jobs | | UNIQUE means 1 invoice per job. RESTRICT means an invoiced job can't be deleted |
| issued_at | DATETIME | NO | | CURRENT_TIMESTAMP | Must be ≥ the job's completed_at |
| services_total | DECIMAL(12,2) | NO | | 0 | **Calculated by trigger** from `job_services.price_charged` |
| parts_total | DECIMAL(12,2) | NO | | 0 | **Calculated by trigger** from `job_parts.line_total` |
| total_amount | DECIMAL(12,2) | (generated) | | | `services_total + parts_total` |
| created_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

## 12. `payments`

| Column | Type | Null | Key | Default | Rules / notes |
|---|---|---|---|---|---|
| payment_id | INT UNSIGNED | NO | PK | auto | |
| invoice_id | INT UNSIGNED | NO | FK → invoices | | |
| amount | DECIMAL(12,2) | NO | | | CHECK > 0. A trigger blocks the sum of payments from exceeding the invoice total |
| method | ENUM('cash','card','bank_transfer') | NO | | | |
| paid_at | DATETIME | NO | | CURRENT_TIMESTAMP | Must be ≥ the invoice's issued_at |
| reference_no | VARCHAR(50) | YES | | NULL | Card slip or bank transaction id |
| created_at | DATETIME | NO | | CURRENT_TIMESTAMP | |

## 13. View `v_invoice_balances`

Derived, never stored, so it can't go stale.

| Column | Meaning |
|---|---|
| invoice_id, invoice_no, job_id, customer_id, customer_name, issued_at | identification |
| services_total, parts_total, total_amount | from `invoices` |
| amount_paid | `SUM(payments.amount)`, 0 if none |
| balance_due | `total_amount − amount_paid` |
| payment_status | `unpaid` (paid = 0), `partially_paid` (0 < paid < total) or `paid` (paid = total) |
| last_payment_at | latest `paid_at` |
