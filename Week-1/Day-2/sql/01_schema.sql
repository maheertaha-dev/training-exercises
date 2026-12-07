-- =====================================================================
--  AutoCare - Vehicle Service & Repair Management System
--  01_schema.sql : tables, constraints, triggers and views
--
--  Target: MySQL 8.0.16 or newer (CHECK constraints are enforced from 8.0.16)
--  Run:    mysql -u root -p < 01_schema.sql
-- =====================================================================

DROP DATABASE IF EXISTS autocare;
CREATE DATABASE autocare CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE autocare;

-- ---------------------------------------------------------------------
-- 1. CUSTOMERS
-- ---------------------------------------------------------------------
CREATE TABLE customers (
    customer_id   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    full_name     VARCHAR(100)  NOT NULL,
    phone         VARCHAR(20)   NOT NULL,
    email         VARCHAR(150)  NULL,
    address       VARCHAR(255)  NULL,
    is_active     BOOLEAN       NOT NULL DEFAULT TRUE,       -- soft delete flag
    created_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (customer_id),
    UNIQUE KEY uq_customers_email (email),                   -- many NULLs allowed
    KEY idx_customers_phone (phone)                          -- front-desk lookup by phone
);

-- ---------------------------------------------------------------------
-- 2. VEHICLES  (one registered owner per vehicle)
-- ---------------------------------------------------------------------
CREATE TABLE vehicles (
    vehicle_id        INT UNSIGNED       NOT NULL AUTO_INCREMENT,
    customer_id       INT UNSIGNED       NOT NULL,
    registration_no   VARCHAR(20)        NOT NULL,
    make              VARCHAR(50)        NOT NULL,
    model             VARCHAR(50)        NOT NULL,
    manufacture_year  SMALLINT UNSIGNED  NOT NULL,
    is_active         BOOLEAN            NOT NULL DEFAULT TRUE,
    created_at        DATETIME           NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at        DATETIME           NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (vehicle_id),
    UNIQUE KEY uq_vehicles_registration (registration_no),
    -- Target for composite FKs: lets bookings/jobs prove "this vehicle belongs to this customer".
    UNIQUE KEY uq_vehicles_id_customer (vehicle_id, customer_id),
    KEY idx_vehicles_customer (customer_id),
    CONSTRAINT fk_vehicles_customer FOREIGN KEY (customer_id)
        REFERENCES customers (customer_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_vehicles_year CHECK (manufacture_year BETWEEN 1950 AND 2100)
);

-- ---------------------------------------------------------------------
-- 3. BRANCHES
-- ---------------------------------------------------------------------
CREATE TABLE branches (
    branch_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    name         VARCHAR(100)  NOT NULL,
    address      VARCHAR(255)  NOT NULL,
    phone        VARCHAR(20)   NULL,
    is_active    BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (branch_id),
    UNIQUE KEY uq_branches_name (name)
);

-- ---------------------------------------------------------------------
-- 4. TECHNICIANS  (each belongs to exactly one branch)
-- ---------------------------------------------------------------------
CREATE TABLE technicians (
    technician_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    branch_id      INT UNSIGNED  NOT NULL,
    full_name      VARCHAR(100)  NOT NULL,
    phone          VARCHAR(20)   NOT NULL,
    email          VARCHAR(150)  NULL,
    is_active      BOOLEAN       NOT NULL DEFAULT TRUE,     -- set FALSE when they leave
    created_at     DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (technician_id),
    UNIQUE KEY uq_technicians_email (email),
    -- Target for composite FK: proves "this technician works at this branch".
    UNIQUE KEY uq_technicians_id_branch (technician_id, branch_id),
    KEY idx_technicians_branch (branch_id),
    CONSTRAINT fk_technicians_branch FOREIGN KEY (branch_id)
        REFERENCES branches (branch_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

-- ---------------------------------------------------------------------
-- 5. SERVICE CATALOGUE  (standard_price = CURRENT price only)
-- ---------------------------------------------------------------------
CREATE TABLE service_catalog (
    service_id      INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    service_code    VARCHAR(20)    NOT NULL,
    name            VARCHAR(100)   NOT NULL,
    description     VARCHAR(255)   NULL,
    standard_price  DECIMAL(12,2)  NOT NULL,
    is_active       BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at      DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (service_id),
    UNIQUE KEY uq_service_catalog_code (service_code),
    CONSTRAINT chk_service_price CHECK (standard_price >= 0)
);

-- ---------------------------------------------------------------------
-- 6. PARTS CATALOGUE  (shared by all branches; unit_price = CURRENT price)
-- ---------------------------------------------------------------------
CREATE TABLE parts (
    part_id      INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    part_code    VARCHAR(30)    NOT NULL,
    name         VARCHAR(100)   NOT NULL,
    unit_price   DECIMAL(12,2)  NOT NULL,
    is_active    BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at   DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at   DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (part_id),
    UNIQUE KEY uq_parts_code (part_code),
    CONSTRAINT chk_parts_price CHECK (unit_price >= 0)
);

-- ---------------------------------------------------------------------
-- 7. BOOKINGS
-- ---------------------------------------------------------------------
CREATE TABLE bookings (
    booking_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    customer_id   INT UNSIGNED  NOT NULL,
    vehicle_id    INT UNSIGNED  NOT NULL,
    branch_id     INT UNSIGNED  NOT NULL,
    scheduled_at  DATETIME      NOT NULL,
    status        ENUM('scheduled','cancelled','attended') NOT NULL DEFAULT 'scheduled',
    cancelled_at  DATETIME      NULL,
    notes         VARCHAR(255)  NULL,
    created_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (booking_id),
    -- Target for the composite FK from jobs: a job opened from a booking must
    -- have the same customer, vehicle and branch as that booking.
    UNIQUE KEY uq_bookings_match (booking_id, customer_id, vehicle_id, branch_id),
    KEY idx_bookings_vehicle_customer (vehicle_id, customer_id),
    KEY idx_bookings_customer (customer_id),
    KEY idx_bookings_branch_time (branch_id, scheduled_at),   -- branch diary for a day
    -- Rule: the booked vehicle must belong to the booking customer.
    CONSTRAINT fk_bookings_vehicle_owner FOREIGN KEY (vehicle_id, customer_id)
        REFERENCES vehicles (vehicle_id, customer_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_bookings_branch FOREIGN KEY (branch_id)
        REFERENCES branches (branch_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    -- cancelled_at is filled exactly when the booking is cancelled
    CONSTRAINT chk_bookings_cancelled_at CHECK ((status = 'cancelled') = (cancelled_at IS NOT NULL))
);

-- ---------------------------------------------------------------------
-- 8. JOBS  (a workshop visit; booking_id is NULL for walk-ins)
-- ---------------------------------------------------------------------
CREATE TABLE jobs (
    job_id        INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    branch_id     INT UNSIGNED  NOT NULL,
    customer_id   INT UNSIGNED  NOT NULL,     -- customer being served/billed for this visit
    vehicle_id    INT UNSIGNED  NOT NULL,
    booking_id    INT UNSIGNED  NULL,         -- NULL = walk-in
    status        ENUM('open','in_progress','completed','cancelled') NOT NULL DEFAULT 'open',
    opened_at     DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at  DATETIME      NULL,
    odometer_km   INT UNSIGNED  NULL,
    notes         VARCHAR(255)  NULL,
    created_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (job_id),
    -- Rule: a booking can lead to at most one job (NULLs are not compared, so walk-ins are fine).
    UNIQUE KEY uq_jobs_booking (booking_id),
    -- Target for composite FK from job_services: a service line belongs to this job AND its branch.
    UNIQUE KEY uq_jobs_id_branch (job_id, branch_id),
    KEY idx_jobs_vehicle_history (vehicle_id, customer_id, opened_at),
    KEY idx_jobs_booking_match (booking_id, customer_id, vehicle_id, branch_id),
    KEY idx_jobs_branch_status_completed (branch_id, status, completed_at),
    KEY idx_jobs_customer (customer_id),
    -- Rule: the job vehicle must belong to the job customer.
    CONSTRAINT fk_jobs_vehicle_owner FOREIGN KEY (vehicle_id, customer_id)
        REFERENCES vehicles (vehicle_id, customer_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_jobs_branch FOREIGN KEY (branch_id)
        REFERENCES branches (branch_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    -- Rule: if the job came from a booking, customer/vehicle/branch must match that booking.
    -- (When booking_id is NULL MySQL skips this check, which is exactly the walk-in case.)
    CONSTRAINT fk_jobs_booking FOREIGN KEY (booking_id, customer_id, vehicle_id, branch_id)
        REFERENCES bookings (booking_id, customer_id, vehicle_id, branch_id)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_jobs_completed_at CHECK ((status = 'completed') = (completed_at IS NOT NULL)),
    CONSTRAINT chk_jobs_completed_after_open CHECK (completed_at IS NULL OR completed_at >= opened_at)
);

-- ---------------------------------------------------------------------
-- 9. JOB_SERVICES  (many-to-many: jobs <-> service_catalog)
-- ---------------------------------------------------------------------
CREATE TABLE job_services (
    job_id         INT UNSIGNED   NOT NULL,
    service_id     INT UNSIGNED   NOT NULL,
    branch_id      INT UNSIGNED   NOT NULL,   -- copy of jobs.branch_id, guarded by fk_job_services_job
    technician_id  INT UNSIGNED   NULL,       -- NULL = not assigned yet
    price_charged  DECIMAL(12,2)  NOT NULL,   -- price SNAPSHOT at the time of the job
    notes          VARCHAR(255)   NULL,
    created_at     DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- Rule: each service appears at most once per job.
    PRIMARY KEY (job_id, service_id),
    KEY idx_job_services_job_branch (job_id, branch_id),
    KEY idx_job_services_service (service_id),
    KEY idx_job_services_technician (technician_id, branch_id),
    CONSTRAINT fk_job_services_job FOREIGN KEY (job_id, branch_id)
        REFERENCES jobs (job_id, branch_id) ON DELETE CASCADE ON UPDATE RESTRICT,
    CONSTRAINT fk_job_services_service FOREIGN KEY (service_id)
        REFERENCES service_catalog (service_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    -- Rule: the technician must work at the job's branch.
    CONSTRAINT fk_job_services_technician FOREIGN KEY (technician_id, branch_id)
        REFERENCES technicians (technician_id, branch_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_job_services_price CHECK (price_charged >= 0)
);

-- ---------------------------------------------------------------------
-- 10. JOB_PARTS  (many-to-many: jobs <-> parts, with quantity)
-- ---------------------------------------------------------------------
CREATE TABLE job_parts (
    job_id              INT UNSIGNED   NOT NULL,
    part_id             INT UNSIGNED   NOT NULL,
    quantity            INT UNSIGNED   NOT NULL,
    unit_price_charged  DECIMAL(12,2)  NOT NULL,   -- price SNAPSHOT at the time of the job
    line_total          DECIMAL(12,2)  AS (quantity * unit_price_charged) STORED,
    created_at          DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- Rule: each part appears at most once per job (use quantity for more).
    PRIMARY KEY (job_id, part_id),
    KEY idx_job_parts_part (part_id),
    CONSTRAINT fk_job_parts_job FOREIGN KEY (job_id)
        REFERENCES jobs (job_id) ON DELETE CASCADE ON UPDATE RESTRICT,
    CONSTRAINT fk_job_parts_part FOREIGN KEY (part_id)
        REFERENCES parts (part_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_job_parts_quantity CHECK (quantity > 0),
    CONSTRAINT chk_job_parts_price CHECK (unit_price_charged >= 0)
);

-- ---------------------------------------------------------------------
-- 11. INVOICES  (one per completed job; immutable once issued)
-- ---------------------------------------------------------------------
CREATE TABLE invoices (
    invoice_id      INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    invoice_no      VARCHAR(20)    NOT NULL,
    job_id          INT UNSIGNED   NOT NULL,
    issued_at       DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    services_total  DECIMAL(12,2)  NOT NULL DEFAULT 0,   -- always calculated by trg_invoices_bi
    parts_total     DECIMAL(12,2)  NOT NULL DEFAULT 0,   -- always calculated by trg_invoices_bi
    total_amount    DECIMAL(12,2)  AS (services_total + parts_total) STORED,
    created_at      DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (invoice_id),
    UNIQUE KEY uq_invoices_no (invoice_no),
    -- Rule: a job generates at most one invoice.
    UNIQUE KEY uq_invoices_job (job_id),
    KEY idx_invoices_issued_at (issued_at),
    -- RESTRICT: an invoiced job can never be deleted (billing history is kept).
    CONSTRAINT fk_invoices_job FOREIGN KEY (job_id)
        REFERENCES jobs (job_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_invoices_totals CHECK (services_total >= 0 AND parts_total >= 0)
);

-- ---------------------------------------------------------------------
-- 12. PAYMENTS  (instalments; append-only ledger)
-- ---------------------------------------------------------------------
CREATE TABLE payments (
    payment_id    INT UNSIGNED   NOT NULL AUTO_INCREMENT,
    invoice_id    INT UNSIGNED   NOT NULL,
    amount        DECIMAL(12,2)  NOT NULL,
    method        ENUM('cash','card','bank_transfer') NOT NULL,
    paid_at       DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    reference_no  VARCHAR(50)    NULL,       -- card slip / bank transaction id
    created_at    DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (payment_id),
    KEY idx_payments_invoice (invoice_id, paid_at),
    KEY idx_payments_paid_at (paid_at),
    CONSTRAINT fk_payments_invoice FOREIGN KEY (invoice_id)
        REFERENCES invoices (invoice_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_payments_amount CHECK (amount > 0)
);


-- =====================================================================
--  TRIGGERS - business rules that a CHECK or FOREIGN KEY cannot express
--  (they need to look at ANOTHER row or table, or at a running total).
-- =====================================================================
DELIMITER $$

-- Helper: raise an error unless the job is still open/in progress.
-- Locks the job row so a line cannot slip in while the job is being invoiced.
CREATE PROCEDURE assert_job_editable(IN p_job_id INT UNSIGNED)
BEGIN
    DECLARE v_status VARCHAR(20);
    SELECT status INTO v_status FROM jobs WHERE job_id = p_job_id FOR UPDATE;
    IF v_status IS NOT NULL AND v_status NOT IN ('open', 'in_progress') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Job lines can only change while the job is open or in progress';
    END IF;
END$$

-- Helper: raise an error if the booking is cancelled.
CREATE PROCEDURE assert_booking_not_cancelled(IN p_booking_id INT UNSIGNED)
BEGIN
    DECLARE v_status VARCHAR(20);
    IF p_booking_id IS NOT NULL THEN
        SELECT status INTO v_status FROM bookings WHERE booking_id = p_booking_id FOR UPDATE;
        IF v_status = 'cancelled' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A cancelled booking cannot lead to a job';
        END IF;
    END IF;
END$$

-- ---------- bookings ----------
CREATE TRIGGER trg_bookings_bu BEFORE UPDATE ON bookings FOR EACH ROW
BEGIN
    IF OLD.status = 'cancelled' AND NEW.status <> 'cancelled' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A cancelled booking cannot be re-activated; create a new booking';
    END IF;
    IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
        IF EXISTS (SELECT 1 FROM jobs WHERE booking_id = OLD.booking_id) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This booking already has a job and cannot be cancelled';
        END IF;
        IF NEW.cancelled_at IS NULL THEN
            SET NEW.cancelled_at = NOW();
        END IF;
    END IF;
END$$

-- ---------- jobs ----------
CREATE TRIGGER trg_jobs_bi BEFORE INSERT ON jobs FOR EACH ROW
BEGIN
    CALL assert_booking_not_cancelled(NEW.booking_id);
    IF NEW.status = 'completed' AND NEW.completed_at IS NULL THEN
        SET NEW.completed_at = NOW();
    END IF;
END$$

-- Opening a job from a booking marks the booking as attended.
CREATE TRIGGER trg_jobs_ai AFTER INSERT ON jobs FOR EACH ROW
BEGIN
    IF NEW.booking_id IS NOT NULL THEN
        UPDATE bookings SET status = 'attended'
         WHERE booking_id = NEW.booking_id AND status = 'scheduled';
    END IF;
END$$

CREATE TRIGGER trg_jobs_bu BEFORE UPDATE ON jobs FOR EACH ROW
BEGIN
    -- An invoiced job is frozen: its billing facts can no longer change.
    IF EXISTS (SELECT 1 FROM invoices WHERE job_id = OLD.job_id) AND (
           NEW.status      <>  OLD.status
        OR NEW.branch_id   <>  OLD.branch_id
        OR NEW.customer_id <>  OLD.customer_id
        OR NEW.vehicle_id  <>  OLD.vehicle_id
        OR NEW.opened_at   <>  OLD.opened_at
        OR NOT (NEW.booking_id   <=> OLD.booking_id)
        OR NOT (NEW.completed_at <=> OLD.completed_at)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Job is invoiced and can no longer be changed';
    END IF;
    IF NOT (NEW.booking_id <=> OLD.booking_id) THEN
        CALL assert_booking_not_cancelled(NEW.booking_id);
    END IF;
    IF NEW.status = 'completed' AND NEW.completed_at IS NULL THEN
        SET NEW.completed_at = NOW();
    END IF;
END$$

CREATE TRIGGER trg_jobs_au AFTER UPDATE ON jobs FOR EACH ROW
BEGIN
    IF NEW.booking_id IS NOT NULL AND NOT (NEW.booking_id <=> OLD.booking_id) THEN
        UPDATE bookings SET status = 'attended'
         WHERE booking_id = NEW.booking_id AND status = 'scheduled';
    END IF;
END$$

-- ---------- job_services / job_parts : lines are frozen after completion ----------
CREATE TRIGGER trg_job_services_bi BEFORE INSERT ON job_services FOR EACH ROW
BEGIN
    CALL assert_job_editable(NEW.job_id);
END$$

CREATE TRIGGER trg_job_services_bu BEFORE UPDATE ON job_services FOR EACH ROW
BEGIN
    CALL assert_job_editable(OLD.job_id);
    CALL assert_job_editable(NEW.job_id);
END$$

CREATE TRIGGER trg_job_services_bd BEFORE DELETE ON job_services FOR EACH ROW
BEGIN
    CALL assert_job_editable(OLD.job_id);
END$$

CREATE TRIGGER trg_job_parts_bi BEFORE INSERT ON job_parts FOR EACH ROW
BEGIN
    CALL assert_job_editable(NEW.job_id);
END$$

CREATE TRIGGER trg_job_parts_bu BEFORE UPDATE ON job_parts FOR EACH ROW
BEGIN
    CALL assert_job_editable(OLD.job_id);
    CALL assert_job_editable(NEW.job_id);
END$$

CREATE TRIGGER trg_job_parts_bd BEFORE DELETE ON job_parts FOR EACH ROW
BEGIN
    CALL assert_job_editable(OLD.job_id);
END$$

-- ---------- invoices ----------
-- Only a completed job with at least one line can be invoiced, and the
-- totals are ALWAYS calculated from the job's price snapshots (never typed in).
CREATE TRIGGER trg_invoices_bi BEFORE INSERT ON invoices FOR EACH ROW
BEGIN
    DECLARE v_status       VARCHAR(20);
    DECLARE v_completed_at DATETIME;
    DECLARE v_services     DECIMAL(12,2);
    DECLARE v_parts        DECIMAL(12,2);
    DECLARE v_lines        INT;

    SELECT status, completed_at INTO v_status, v_completed_at
      FROM jobs WHERE job_id = NEW.job_id FOR UPDATE;

    IF v_status IS NULL OR v_status <> 'completed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a completed job can be invoiced';
    END IF;
    IF NEW.issued_at < v_completed_at THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice cannot be issued before the job was completed';
    END IF;

    SELECT COALESCE(SUM(price_charged), 0), COUNT(*) INTO v_services, v_lines
      FROM job_services WHERE job_id = NEW.job_id;
    SELECT COALESCE(SUM(line_total), 0), v_lines + COUNT(*) INTO v_parts, v_lines
      FROM job_parts WHERE job_id = NEW.job_id;

    IF v_lines = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot invoice a job with no services or parts';
    END IF;

    SET NEW.services_total = v_services;
    SET NEW.parts_total    = v_parts;
END$$

CREATE TRIGGER trg_invoices_bu BEFORE UPDATE ON invoices FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoices are immutable once issued';
END$$

CREATE TRIGGER trg_invoices_bd BEFORE DELETE ON invoices FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoices cannot be deleted (billing history must be kept)';
END$$

-- ---------- payments ----------
-- Total payments may never exceed the invoice total. Locking the invoice row
-- (FOR UPDATE) makes two simultaneous payments for one invoice run one after
-- the other, so both cannot pass the check at the same time.
CREATE TRIGGER trg_payments_bi BEFORE INSERT ON payments FOR EACH ROW
BEGIN
    DECLARE v_total     DECIMAL(12,2);
    DECLARE v_issued_at DATETIME;
    DECLARE v_paid      DECIMAL(12,2);

    SELECT total_amount, issued_at INTO v_total, v_issued_at
      FROM invoices WHERE invoice_id = NEW.invoice_id FOR UPDATE;

    IF v_total IS NOT NULL THEN
        IF NEW.paid_at < v_issued_at THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment date cannot be before the invoice date';
        END IF;
        SELECT COALESCE(SUM(amount), 0) INTO v_paid
          FROM payments WHERE invoice_id = NEW.invoice_id;
        IF v_paid + NEW.amount > v_total THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment exceeds the outstanding invoice balance';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_payments_bu BEFORE UPDATE ON payments FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payments are immutable (no refunds or edits in this system)';
END$$

CREATE TRIGGER trg_payments_bd BEFORE DELETE ON payments FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payments cannot be deleted (billing history must be kept)';
END$$

DELIMITER ;


-- =====================================================================
--  VIEW - invoice balance and payment status are DERIVED, never stored,
--  so they can never go out of sync with the payments table.
-- =====================================================================
CREATE VIEW v_invoice_balances AS
SELECT
    i.invoice_id,
    i.invoice_no,
    i.job_id,
    j.customer_id,
    c.full_name                                     AS customer_name,
    i.issued_at,
    i.services_total,
    i.parts_total,
    i.total_amount,
    COALESCE(p.amount_paid, 0)                      AS amount_paid,
    i.total_amount - COALESCE(p.amount_paid, 0)     AS balance_due,
    CASE
        WHEN COALESCE(p.amount_paid, 0) = 0              THEN 'unpaid'
        WHEN COALESCE(p.amount_paid, 0) < i.total_amount THEN 'partially_paid'
        ELSE 'paid'
    END                                             AS payment_status,
    p.last_payment_at
FROM invoices  i
JOIN jobs      j ON j.job_id      = i.job_id
JOIN customers c ON c.customer_id = j.customer_id
LEFT JOIN (
    SELECT invoice_id, SUM(amount) AS amount_paid, MAX(paid_at) AS last_payment_at
      FROM payments
     GROUP BY invoice_id
) p ON p.invoice_id = i.invoice_id;
