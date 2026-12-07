# AutoCare — Entity Relationship Diagram

GitHub renders this diagram automatically. For a PNG, paste
[`erd.dbml`](erd.dbml) into <https://dbdiagram.io> and use *Export → PNG*.

## How to read the crow's-foot symbols

| Symbol | Meaning |
|---|---|
| `\|\|` | exactly one (mandatory) |
| `o\|` / `\|o` | zero or one (optional) |
| `o{` / `}o` | zero or many (optional) |

## Relationship diagram

```mermaid
erDiagram
    CUSTOMERS       ||--o{ VEHICLES        : "owns"
    CUSTOMERS       ||--o{ BOOKINGS        : "makes"
    VEHICLES        ||--o{ BOOKINGS        : "is booked in"
    BRANCHES        ||--o{ BOOKINGS        : "receives"
    BRANCHES        ||--o{ TECHNICIANS     : "employs"
    BRANCHES        ||--o{ JOBS            : "hosts"
    CUSTOMERS       ||--o{ JOBS            : "is served in"
    VEHICLES        ||--o{ JOBS            : "is serviced in"
    BOOKINGS        |o--o| JOBS            : "leads to (walk-in = no booking)"
    JOBS            ||--o{ JOB_SERVICES    : "includes"
    SERVICE_CATALOG ||--o{ JOB_SERVICES    : "is performed as"
    TECHNICIANS     |o--o{ JOB_SERVICES    : "performs"
    JOBS            ||--o{ JOB_PARTS       : "uses"
    PARTS           ||--o{ JOB_PARTS       : "is used as"
    JOBS            ||--o| INVOICES        : "is billed by"
    INVOICES        ||--o{ PAYMENTS        : "is settled by"

    CUSTOMERS {
        int customer_id PK
        varchar full_name
        varchar phone
        varchar email UK "nullable"
        varchar address "nullable"
        boolean is_active
    }
    VEHICLES {
        int vehicle_id PK
        int customer_id FK "owner"
        varchar registration_no UK
        varchar make
        varchar model
        smallint manufacture_year
    }
    BRANCHES {
        int branch_id PK
        varchar name UK
        varchar address
        varchar phone
    }
    TECHNICIANS {
        int technician_id PK
        int branch_id FK
        varchar full_name
        varchar phone
        varchar email UK "nullable"
        boolean is_active
    }
    SERVICE_CATALOG {
        int service_id PK
        varchar service_code UK
        varchar name
        decimal standard_price "current price"
    }
    PARTS {
        int part_id PK
        varchar part_code UK
        varchar name
        decimal unit_price "current price"
    }
    BOOKINGS {
        int booking_id PK
        int customer_id FK
        int vehicle_id FK
        int branch_id FK
        datetime scheduled_at
        enum status "scheduled|cancelled|attended"
        datetime cancelled_at "nullable"
    }
    JOBS {
        int job_id PK
        int branch_id FK
        int customer_id FK
        int vehicle_id FK
        int booking_id FK, UK "nullable = walk-in"
        enum status "open|in_progress|completed|cancelled"
        datetime opened_at
        datetime completed_at "nullable"
    }
    JOB_SERVICES {
        int job_id PK, FK
        int service_id PK, FK
        int branch_id FK "= job branch"
        int technician_id FK "nullable"
        decimal price_charged "snapshot"
    }
    JOB_PARTS {
        int job_id PK, FK
        int part_id PK, FK
        int quantity "> 0"
        decimal unit_price_charged "snapshot"
        decimal line_total "generated"
    }
    INVOICES {
        int invoice_id PK
        varchar invoice_no UK
        int job_id FK, UK
        datetime issued_at
        decimal services_total
        decimal parts_total
        decimal total_amount "generated"
    }
    PAYMENTS {
        int payment_id PK
        int invoice_id FK
        decimal amount "> 0"
        enum method "cash|card|bank_transfer"
        datetime paid_at
    }
```

## Relationship summary

| Relationship | Type | Optional? | Implemented by |
|---|---|---|---|
| Customer → Vehicles | 1 : N | A customer may have 0 vehicles; a vehicle must have exactly 1 owner | `vehicles.customer_id` NOT NULL FK |
| Branch → Technicians | 1 : N | A technician must belong to exactly 1 branch | `technicians.branch_id` NOT NULL FK |
| Customer / Vehicle / Branch → Bookings | 1 : N each | All mandatory on a booking | three NOT NULL FKs (vehicle+customer as one composite FK) |
| Customer / Vehicle / Branch → Jobs | 1 : N each | All mandatory on a job | three NOT NULL FKs (vehicle+customer as one composite FK) |
| **Booking ↔ Job** | **1 : 1, optional on both sides** | A booking may never become a job (cancelled / no-show); a job may have no booking (walk-in) | `jobs.booking_id` NULLable + **UNIQUE** |
| **Job ↔ Service catalogue** | **M : N** | A job can have many services; a service appears on many jobs | junction table `job_services` |
| **Job ↔ Parts** | **M : N** (with quantity) | | junction table `job_parts` |
| Technician → Job services | 1 : N, optional | A service line may be unassigned | `job_services.technician_id` NULLable FK |
| **Job ↔ Invoice** | **1 : 1, optional** | A job has 0 or 1 invoice; an invoice has exactly 1 job | `invoices.job_id` NOT NULL + **UNIQUE** |
| Invoice → Payments | 1 : N | 0 payments = unpaid | `payments.invoice_id` NOT NULL FK |
