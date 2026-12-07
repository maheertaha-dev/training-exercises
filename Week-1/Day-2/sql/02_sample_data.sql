-- =====================================================================
--  AutoCare - 02_sample_data.sql
--  Scenarios covered:
--    A. Example workflow: Ali, Toyota Corolla LEA-1234, Johar Town, invoice 4,600
--       paid 3,000 by card + 1,600 cash, then a catalogue price change
--    B. Walk-in job (no booking) with an UNPAID invoice          - Sara
--    C. Cancelled booking that never becomes a job               - Usman
--    D. Walk-in job with a PARTIALLY PAID invoice                - Usman
--    E. Job still in progress (not invoiced), priced AFTER the
--       catalogue change, shows the new price being snapshotted  - Hina
--    F. A future booking that is still 'scheduled'               - Ali, 2nd car
--  Run after 01_schema.sql:  mysql -u root -p autocare < 02_sample_data.sql
-- =====================================================================
USE autocare;

-- ---------- master data ----------
INSERT INTO branches (branch_id, name, address, phone) VALUES
    (1, 'Johar Town',  '45-B Main Boulevard, Johar Town, Lahore', '042-35111111'),
    (2, 'DHA Phase 5', '12 CCA, DHA Phase 5, Lahore',             '042-35222222'),
    (3, 'Gulberg',     '88 MM Alam Road, Gulberg III, Lahore',    '042-35333333');

INSERT INTO technicians (technician_id, branch_id, full_name, phone, email) VALUES
    (1, 1, 'Bilal Ahmed',   '0301-1111111', 'bilal@autocare.example'),
    (2, 1, 'Kamran Shah',   '0301-2222222', 'kamran@autocare.example'),
    (3, 2, 'Faisal Iqbal',  '0301-3333333', 'faisal@autocare.example'),
    (4, 2, 'Zeeshan Ali',   '0301-4444444', NULL),
    (5, 3, 'Imran Qureshi', '0301-5555555', 'imran@autocare.example');

INSERT INTO service_catalog (service_id, service_code, name, standard_price) VALUES
    (1, 'OIL_CHANGE',  'Oil change',         2000.00),
    (2, 'BRAKE_INSP',  'Brake inspection',   1000.00),
    (3, 'WHEEL_ALIGN', 'Wheel alignment',    1500.00),
    (4, 'AC_SERVICE',  'AC service',         3500.00),
    (5, 'GEN_INSP',    'General inspection',  800.00);

INSERT INTO parts (part_id, part_code, name, unit_price) VALUES
    (1, 'OF-001', 'Oil filter',            800.00),
    (2, 'AF-002', 'Air filter',           1200.00),
    (3, 'BP-003', 'Brake pads (set)',     4500.00),
    (4, 'EO-004', 'Engine oil 4L 5W-30',  6500.00);

INSERT INTO customers (customer_id, full_name, phone, email, address) VALUES
    (1, 'Ali Raza',    '0300-1234567', 'ali.raza@example.com', 'Johar Town, Lahore'),
    (2, 'Sara Khan',   '0321-7654321', NULL,                   'DHA Phase 5, Lahore'),
    (3, 'Usman Tariq', '0333-1112223', 'usman.t@example.com',  'Gulberg, Lahore'),
    (4, 'Hina Malik',  '0345-9998887', 'hina.m@example.com',   NULL);

-- Ali owns TWO vehicles (customer 1 : N vehicles)
INSERT INTO vehicles (vehicle_id, customer_id, registration_no, make, model, manufacture_year) VALUES
    (1, 1, 'LEA-1234', 'Toyota', 'Corolla',  2018),
    (2, 1, 'LEB-5678', 'Honda',  'City',     2021),
    (3, 2, 'LEC-9012', 'Suzuki', 'Alto',     2020),
    (4, 3, 'LED-3456', 'Honda',  'Civic',    2019),
    (5, 4, 'LEE-7890', 'Kia',    'Sportage', 2022);


-- =====================================================================
-- A. EXAMPLE WORKFLOW - Ali, Toyota Corolla LEA-1234, Johar Town
-- =====================================================================
INSERT INTO bookings (booking_id, customer_id, vehicle_id, branch_id, scheduled_at) VALUES
    (1, 1, 1, 1, '2026-11-10 10:00:00');

-- Vehicle arrives: open job 1 from booking 1 (trigger marks booking 1 'attended')
INSERT INTO jobs (job_id, branch_id, customer_id, vehicle_id, booking_id, status, opened_at, odometer_km)
VALUES (1, 1, 1, 1, 1, 'in_progress', '2026-11-10 10:15:00', 64250);

-- Services: price is COPIED from the catalogue into price_charged (snapshot).
-- Two different technicians from the Johar Town branch.
INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 1, service_id, 1, 1, standard_price FROM service_catalog WHERE service_code = 'OIL_CHANGE';   -- Bilal

INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 1, service_id, 1, 2, standard_price FROM service_catalog WHERE service_code = 'BRAKE_INSP';   -- Kamran

-- Parts: two oil filters at the current price (snapshot)
INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged)
SELECT 1, part_id, 2, unit_price FROM parts WHERE part_code = 'OF-001';

-- Job finished
UPDATE jobs SET status = 'completed', completed_at = '2026-11-10 13:30:00' WHERE job_id = 1;

-- Invoice: totals are calculated by the trigger -> 2000 + 1000 + 2 x 800 = 4600
INSERT INTO invoices (invoice_id, invoice_no, job_id, issued_at)
VALUES (1, 'INV-2026-0001', 1, '2026-11-10 13:40:00');

-- Ali pays in two instalments
INSERT INTO payments (invoice_id, amount, method, paid_at, reference_no) VALUES
    (1, 3000.00, 'card', '2026-11-10 13:45:00', 'POS-889201');
INSERT INTO payments (invoice_id, amount, method, paid_at, reference_no) VALUES
    (1, 1600.00, 'cash', '2026-11-18 17:10:00', NULL);


-- =====================================================================
-- B. WALK-IN JOB with an UNPAID invoice - Sara, Suzuki Alto, DHA Phase 5
-- =====================================================================
INSERT INTO jobs (job_id, branch_id, customer_id, vehicle_id, booking_id, status, opened_at)
VALUES (2, 2, 2, 3, NULL, 'in_progress', '2026-11-14 16:00:00');          -- booking_id NULL = walk-in

INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 2, service_id, 2, 3, standard_price FROM service_catalog WHERE service_code = 'WHEEL_ALIGN';  -- Faisal
INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 2, service_id, 2, 4, standard_price FROM service_catalog WHERE service_code = 'GEN_INSP';     -- Zeeshan
INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged)
SELECT 2, part_id, 1, unit_price FROM parts WHERE part_code = 'AF-002';

UPDATE jobs SET status = 'completed', completed_at = '2026-11-14 18:00:00' WHERE job_id = 2;

INSERT INTO invoices (invoice_id, invoice_no, job_id, issued_at)
VALUES (2, 'INV-2026-0002', 2, '2026-11-14 18:05:00');                    -- 1500 + 800 + 1200 = 3500, no payments


-- =====================================================================
-- C. CANCELLED BOOKING - Usman, Honda Civic, Gulberg
-- =====================================================================
INSERT INTO bookings (booking_id, customer_id, vehicle_id, branch_id, scheduled_at, notes)
VALUES (2, 3, 4, 3, '2026-11-12 11:00:00', 'Customer requested AC check');

UPDATE bookings
   SET status = 'cancelled', cancelled_at = '2026-11-11 19:20:00', notes = 'Cancelled by customer over phone'
 WHERE booking_id = 2;


-- =====================================================================
-- D. WALK-IN JOB with a PARTIALLY PAID invoice - Usman comes in later
-- =====================================================================
INSERT INTO jobs (job_id, branch_id, customer_id, vehicle_id, booking_id, status, opened_at)
VALUES (3, 3, 3, 4, NULL, 'in_progress', '2026-11-20 09:30:00');

INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 3, service_id, 3, 5, standard_price FROM service_catalog WHERE service_code = 'OIL_CHANGE';   -- Imran
INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged)
SELECT 3, part_id, 1, unit_price FROM parts WHERE part_code = 'EO-004';

UPDATE jobs SET status = 'completed', completed_at = '2026-11-20 11:00:00' WHERE job_id = 3;

INSERT INTO invoices (invoice_id, invoice_no, job_id, issued_at)
VALUES (3, 'INV-2026-0003', 3, '2026-11-20 11:05:00');                    -- 2000 + 6500 = 8500

INSERT INTO payments (invoice_id, amount, method, paid_at, reference_no) VALUES
    (3, 5000.00, 'bank_transfer', '2026-11-21 10:00:00', 'IBFT-55120934');  -- 3500 still due


-- =====================================================================
-- CATALOGUE PRICE CHANGE (after all the November invoices)
-- Invoices 1-3 must NOT change - they use the snapshot columns.
-- =====================================================================
UPDATE service_catalog SET standard_price = 2500.00 WHERE service_code = 'OIL_CHANGE';
UPDATE parts           SET unit_price     =  950.00 WHERE part_code    = 'OF-001';


-- =====================================================================
-- E. JOB IN PROGRESS, priced at the NEW catalogue price - Hina, DHA Phase 5
-- =====================================================================
INSERT INTO jobs (job_id, branch_id, customer_id, vehicle_id, booking_id, status, opened_at)
VALUES (4, 2, 4, 5, NULL, 'in_progress', '2026-12-06 12:00:00');

INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 4, service_id, 2, 3, standard_price FROM service_catalog WHERE service_code = 'OIL_CHANGE';   -- 2500 now
INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged)
SELECT 4, service_id, 2, NULL, standard_price FROM service_catalog WHERE service_code = 'AC_SERVICE'; -- not assigned yet
INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged)
SELECT 4, part_id, 1, unit_price FROM parts WHERE part_code = 'OF-001';                              -- 950 now


-- =====================================================================
-- F. FUTURE BOOKING still scheduled - Ali's Honda City
-- =====================================================================
INSERT INTO bookings (booking_id, customer_id, vehicle_id, branch_id, scheduled_at)
VALUES (3, 1, 2, 1, '2026-12-20 09:30:00');


-- ---------- quick check ----------
SELECT invoice_no, customer_name, total_amount, amount_paid, balance_due, payment_status
  FROM v_invoice_balances ORDER BY invoice_id;
