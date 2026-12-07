-- =====================================================================
--  AutoCare - 04_edge_case_tests.sql
--  Tries to BREAK every business rule. Each attempt runs inside its own
--  transaction and is rolled back, so the sample data is never changed.
--  A test PASSES when the database REJECTS the bad statement.
--
--  Run after 01 and 02:  mysql -u root -p -t autocare < 04_edge_case_tests.sql
-- =====================================================================
USE autocare;

DROP TEMPORARY TABLE IF EXISTS test_results;
CREATE TEMPORARY TABLE test_results (
    test_no   INT AUTO_INCREMENT PRIMARY KEY,
    rule      VARCHAR(120),
    result    VARCHAR(4),
    db_error  VARCHAR(255)
);

DROP PROCEDURE IF EXISTS run_sql;
DROP PROCEDURE IF EXISTS expect_error_after;
DROP PROCEDURE IF EXISTS expect_error;
DELIMITER $$
CREATE PROCEDURE run_sql(IN p_sql TEXT)
BEGIN
    SET @stmt = p_sql;
    PREPARE s FROM @stmt;
    EXECUTE s;
    DEALLOCATE PREPARE s;
END$$

-- Runs p_setup (must succeed), then p_sql (must FAIL), then rolls everything back.
CREATE PROCEDURE expect_error_after(IN p_rule VARCHAR(120), IN p_setup TEXT, IN p_sql TEXT)
BEGIN
    DECLARE v_failed BOOLEAN DEFAULT FALSE;
    DECLARE v_msg    VARCHAR(255) DEFAULT NULL;
    START TRANSACTION;
    IF p_setup IS NOT NULL THEN
        CALL run_sql(p_setup);
    END IF;
    BEGIN
        -- SQLWARNING too: in strict mode some rejections (e.g. a bad ENUM value)
        -- are raised with the warning-class SQLSTATE '01000'.
        DECLARE EXIT HANDLER FOR SQLEXCEPTION, SQLWARNING
        BEGIN
            GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
            SET v_failed = TRUE;
        END;
        CALL run_sql(p_sql);
    END;
    ROLLBACK;
    INSERT INTO test_results (rule, result, db_error)
    VALUES (p_rule, IF(v_failed, 'PASS', 'FAIL'), COALESCE(v_msg, '!! statement was accepted'));
END$$

CREATE PROCEDURE expect_error(IN p_rule VARCHAR(120), IN p_sql TEXT)
BEGIN
    CALL expect_error_after(p_rule, NULL, p_sql);
END$$
DELIMITER ;

-- ---------- customers & vehicles ----------
CALL expect_error('Registration number is unique',
  "INSERT INTO vehicles (customer_id, registration_no, make, model, manufacture_year) VALUES (2, 'LEA-1234', 'Honda', 'Civic', 2020)");
CALL expect_error('Registration uniqueness ignores letter case',
  "INSERT INTO vehicles (customer_id, registration_no, make, model, manufacture_year) VALUES (2, 'lea-1234', 'Honda', 'Civic', 2020)");
CALL expect_error('Vehicle must have an existing owner',
  "INSERT INTO vehicles (customer_id, registration_no, make, model, manufacture_year) VALUES (999, 'XYZ-1', 'Honda', 'Civic', 2020)");
CALL expect_error('Manufacturing year must be realistic',
  "INSERT INTO vehicles (customer_id, registration_no, make, model, manufacture_year) VALUES (1, 'XYZ-2', 'Honda', 'Civic', 1800)");
CALL expect_error('Customer with vehicles cannot be deleted',
  "DELETE FROM customers WHERE customer_id = 1");

-- ---------- branches & technicians ----------
CALL expect_error('Technician must belong to an existing branch',
  "INSERT INTO technicians (branch_id, full_name, phone) VALUES (99, 'Ghost', '0300')");
CALL expect_error('Branch with technicians cannot be deleted',
  "DELETE FROM branches WHERE branch_id = 3");
CALL expect_error('Technician with job history cannot be deleted',
  "DELETE FROM technicians WHERE technician_id = 1");

-- ---------- bookings ----------
CALL expect_error('Booking vehicle must belong to booking customer',
  "INSERT INTO bookings (customer_id, vehicle_id, branch_id, scheduled_at) VALUES (2, 1, 1, '2026-12-15 10:00')");
CALL expect_error('Booking status limited to scheduled/cancelled/attended',
  "INSERT INTO bookings (customer_id, vehicle_id, branch_id, scheduled_at, status) VALUES (1, 1, 1, '2026-12-15 10:00', 'no_show')");
CALL expect_error('Cancelled booking cannot be re-activated',
  "UPDATE bookings SET status = 'scheduled', cancelled_at = NULL WHERE booking_id = 2");
CALL expect_error('Booking that already has a job cannot be cancelled',
  "UPDATE bookings SET status = 'cancelled' WHERE booking_id = 1");
CALL expect_error('cancelled_at only allowed on cancelled bookings',
  "UPDATE bookings SET cancelled_at = NOW() WHERE booking_id = 3");

-- ---------- jobs ----------
CALL expect_error('Cancelled booking cannot lead to a job',
  "INSERT INTO jobs (branch_id, customer_id, vehicle_id, booking_id) VALUES (3, 3, 4, 2)");
CALL expect_error('A booking can lead to at most one job',
  "INSERT INTO jobs (branch_id, customer_id, vehicle_id, booking_id) VALUES (1, 1, 1, 1)");
CALL expect_error('Job vehicle must belong to job customer (walk-in)',
  "INSERT INTO jobs (branch_id, customer_id, vehicle_id) VALUES (1, 2, 1)");
-- booking 3 is Ali's Honda City (vehicle 2) at Johar Town; try to open it for his Corolla (vehicle 1)
CALL expect_error('Job must use the same vehicle as its booking',
  "INSERT INTO jobs (branch_id, customer_id, vehicle_id, booking_id) VALUES (1, 1, 1, 3)");
CALL expect_error('Job must have the same customer as its booking',
  "INSERT INTO jobs (branch_id, customer_id, vehicle_id, booking_id) VALUES (1, 2, 3, 3)");
CALL expect_error('Job must be at the same branch as its booking',
  "INSERT INTO jobs (branch_id, customer_id, vehicle_id, booking_id) VALUES (2, 1, 2, 3)");
CALL expect_error('Completion time cannot be before opening time',
  "UPDATE jobs SET status = 'completed', completed_at = '2026-01-01' WHERE job_id = 4");
CALL expect_error('Unfinished job cannot have a completion time',
  "UPDATE jobs SET completed_at = '2026-12-07 10:00' WHERE job_id = 4");
CALL expect_error('Invoiced job cannot be deleted',
  "DELETE FROM jobs WHERE job_id = 1");
CALL expect_error('Invoiced job cannot be re-opened',
  "UPDATE jobs SET status = 'in_progress', completed_at = NULL WHERE job_id = 1");
CALL expect_error('Invoiced job cannot move to another vehicle',
  "UPDATE jobs SET vehicle_id = 2 WHERE job_id = 1");

-- ---------- job services ----------
CALL expect_error('Same service only once per job',
  "INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged) VALUES (4, 1, 2, 4, 2500)");
CALL expect_error('Technician must work at the job branch',
  "INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged) VALUES (4, 3, 2, 1, 1500)");
CALL expect_error('Service line branch must equal the job branch',
  "INSERT INTO job_services (job_id, service_id, branch_id, technician_id, price_charged) VALUES (4, 3, 1, 1, 1500)");
CALL expect_error('Service price cannot be negative',
  "INSERT INTO job_services (job_id, service_id, branch_id, price_charged) VALUES (4, 3, 2, -1)");
CALL expect_error('Catalogue service price cannot be negative',
  "UPDATE service_catalog SET standard_price = -5 WHERE service_id = 1");
CALL expect_error('Service code is unique',
  "INSERT INTO service_catalog (service_code, name, standard_price) VALUES ('OIL_CHANGE', 'Dup', 1)");
CALL expect_error('Service used on jobs cannot be deleted from catalogue',
  "DELETE FROM service_catalog WHERE service_id = 1");
CALL expect_error('Lines of a completed job are frozen (add)',
  "INSERT INTO job_services (job_id, service_id, branch_id, price_charged) VALUES (1, 3, 1, 1500)");
CALL expect_error('Lines of a completed job are frozen (change price)',
  "UPDATE job_services SET price_charged = 0 WHERE job_id = 1 AND service_id = 1");
CALL expect_error('Lines of a completed job are frozen (remove)',
  "DELETE FROM job_services WHERE job_id = 1 AND service_id = 2");

-- ---------- job parts ----------
CALL expect_error('Same part only once per job',
  "INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged) VALUES (4, 1, 1, 950)");
CALL expect_error('Part quantity must be positive (zero)',
  "INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged) VALUES (4, 2, 0, 1200)");
CALL expect_error('Part quantity must be positive (negative)',
  "INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged) VALUES (4, 2, -3, 1200)");
CALL expect_error('Part price cannot be negative',
  "INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged) VALUES (4, 2, 1, -100)");
CALL expect_error('Part code is unique',
  "INSERT INTO parts (part_code, name, unit_price) VALUES ('OF-001', 'Dup', 1)");
CALL expect_error('Part used on jobs cannot be deleted from catalogue',
  "DELETE FROM parts WHERE part_id = 1");
CALL expect_error('Line total cannot be typed in (it is calculated)',
  "INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged, line_total) VALUES (4, 2, 1, 1200, 1)");

-- ---------- invoices ----------
CALL expect_error('Unfinished job cannot be invoiced',
  "INSERT INTO invoices (invoice_no, job_id) VALUES ('INV-TEST-1', 4)");
CALL expect_error('A job has at most one invoice',
  "INSERT INTO invoices (invoice_no, job_id, issued_at) VALUES ('INV-TEST-2', 1, '2026-11-30')");
CALL expect_error_after('Invoice number is unique',
  "UPDATE jobs SET status = 'completed', completed_at = '2026-12-07 10:00' WHERE job_id = 4",
  "INSERT INTO invoices (invoice_no, job_id) VALUES ('INV-2026-0001', 4)");
CALL expect_error_after('Job with no services or parts cannot be invoiced',
  "INSERT INTO jobs (job_id, branch_id, customer_id, vehicle_id, status, opened_at, completed_at) VALUES (99, 1, 1, 2, 'completed', '2026-12-01 09:00', '2026-12-01 10:00')",
  "INSERT INTO invoices (invoice_no, job_id, issued_at) VALUES ('INV-TEST-4', 99, '2026-12-01 11:00')");
CALL expect_error_after('Invoice cannot be dated before job completion',
  "UPDATE jobs SET status = 'completed', completed_at = '2026-12-07 10:00' WHERE job_id = 4",
  "INSERT INTO invoices (invoice_no, job_id, issued_at) VALUES ('INV-TEST-5', 4, '2026-12-06 13:00')");
CALL expect_error('Invoice total cannot be typed in (it is calculated)',
  "INSERT INTO invoices (invoice_no, job_id, total_amount) VALUES ('INV-TEST-3', 4, 1)");
CALL expect_error_after('Cancelled job cannot be invoiced',
  "UPDATE jobs SET status = 'cancelled' WHERE job_id = 4",
  "INSERT INTO invoices (invoice_no, job_id) VALUES ('INV-TEST-6', 4)");
CALL expect_error('Issued invoice cannot be edited',
  "UPDATE invoices SET services_total = 0 WHERE invoice_id = 1");
CALL expect_error('Invoice cannot be deleted',
  "DELETE FROM invoices WHERE invoice_id = 2");

-- ---------- payments ----------
CALL expect_error('Payment amount must be positive (zero)',
  "INSERT INTO payments (invoice_id, amount, method) VALUES (2, 0, 'cash')");
CALL expect_error('Payment amount must be positive (negative = refund)',
  "INSERT INTO payments (invoice_id, amount, method) VALUES (3, -500, 'cash')");
CALL expect_error('Payment method must be cash/card/bank_transfer',
  "INSERT INTO payments (invoice_id, amount, method) VALUES (2, 100, 'cheque')");
CALL expect_error('Cannot pay more than the invoice total (single)',
  "INSERT INTO payments (invoice_id, amount, method) VALUES (2, 3500.01, 'cash')");
CALL expect_error('Cannot pay more than the balance (instalments)',
  "INSERT INTO payments (invoice_id, amount, method) VALUES (3, 3600, 'card')");
CALL expect_error('Fully paid invoice accepts no more payments',
  "INSERT INTO payments (invoice_id, amount, method) VALUES (1, 1, 'cash')");
CALL expect_error('Payment cannot be dated before the invoice',
  "INSERT INTO payments (invoice_id, amount, method, paid_at) VALUES (2, 100, 'cash', '2026-11-01')");
CALL expect_error('Payment must reference an existing invoice',
  "INSERT INTO payments (invoice_id, amount, method) VALUES (999, 100, 'cash')");
CALL expect_error('Payments cannot be edited',
  "UPDATE payments SET amount = 1 WHERE payment_id = 1");
CALL expect_error('Payments cannot be deleted',
  "DELETE FROM payments WHERE payment_id = 1");

-- ---------- results ----------
SELECT test_no, result, rule, db_error FROM test_results ORDER BY test_no;

SELECT SUM(result = 'PASS') AS passed,
       SUM(result = 'FAIL') AS failed,
       COUNT(*)             AS total
  FROM test_results;

-- Positive checks: these SHOULD work (also rolled back)
START TRANSACTION;
  -- paying exactly the remaining balance is allowed
  INSERT INTO payments (invoice_id, amount, method, paid_at) VALUES (3, 3500, 'cash', '2026-12-01 10:00');
  SELECT invoice_no, balance_due, payment_status FROM v_invoice_balances WHERE invoice_id = 3;
  -- a non-invoiced job can still be edited and completed, then invoiced
  INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged) VALUES (4, 2, 1, 1200);
  UPDATE jobs SET status = 'completed' WHERE job_id = 4;        -- completed_at auto-filled
  INSERT INTO invoices (invoice_no, job_id) VALUES ('INV-TEST-OK', 4);
  SELECT invoice_no, services_total, parts_total, total_amount FROM invoices WHERE invoice_no = 'INV-TEST-OK';
  -- a walk-in job may be opened for any vehicle of the right owner with no booking
  INSERT INTO jobs (branch_id, customer_id, vehicle_id) VALUES (3, 1, 2);
  -- opening a job from a scheduled booking flips the booking to 'attended'
  INSERT INTO jobs (branch_id, customer_id, vehicle_id, booking_id) VALUES (1, 1, 2, 3);
  SELECT booking_id, status FROM bookings WHERE booking_id = 3;
ROLLBACK;

-- KNOWN MySQL BEHAVIOUR (application-level validation needed):
-- quantity is INT UNSIGNED, so a fractional quantity can never be STORED,
-- but MySQL silently ROUNDS fractional input (1.5 -> 2) instead of rejecting it.
-- The application must reject non-integer quantities before they reach the DB.
START TRANSACTION;
  INSERT INTO job_parts (job_id, part_id, quantity, unit_price_charged) VALUES (4, 2, 1.5, 1200);
  SELECT 'Fractional input 1.5 was stored as' AS note, quantity FROM job_parts WHERE job_id = 4 AND part_id = 2;
ROLLBACK;

DROP PROCEDURE expect_error;
DROP PROCEDURE expect_error_after;
DROP PROCEDURE run_sql;
