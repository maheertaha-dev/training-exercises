-- =====================================================================
--  AutoCare - 03_queries.sql
--  Change the @variables at the top of each query to look up other records.
-- =====================================================================
USE autocare;


-- ---------------------------------------------------------------------
-- (a) VEHICLE SERVICE HISTORY
--     Every visit of one vehicle, newest first, with what was done and billed.
--     Sub-queries are used for the services/parts lists so that joining
--     services AND parts does not multiply rows (and totals) together.
-- ---------------------------------------------------------------------
SET @registration_no = 'LEA-1234';

SELECT
    v.registration_no,
    CONCAT(v.make, ' ', v.model, ' (', v.manufacture_year, ')')      AS vehicle,
    j.job_id,
    br.name                                                          AS branch,
    IF(j.booking_id IS NULL, 'walk-in', 'booked')                    AS visit_type,
    j.opened_at,
    j.completed_at,
    j.status                                                         AS job_status,
    (SELECT GROUP_CONCAT(sc.name ORDER BY sc.name SEPARATOR ', ')
       FROM job_services js
       JOIN service_catalog sc ON sc.service_id = js.service_id
      WHERE js.job_id = j.job_id)                                    AS services,
    (SELECT GROUP_CONCAT(CONCAT(p.name, ' x', jp.quantity) ORDER BY p.name SEPARATOR ', ')
       FROM job_parts jp
       JOIN parts p ON p.part_id = jp.part_id
      WHERE jp.job_id = j.job_id)                                    AS parts_used,
    ib.invoice_no,
    ib.total_amount,
    ib.payment_status
FROM vehicles v
JOIN jobs     j  ON j.vehicle_id = v.vehicle_id
JOIN branches br ON br.branch_id = j.branch_id
LEFT JOIN v_invoice_balances ib ON ib.job_id = j.job_id
WHERE v.registration_no = @registration_no
ORDER BY j.opened_at DESC;


-- ---------------------------------------------------------------------
-- (b) SERVICES AND PARTS FOR ONE JOB
--     One combined line list (like the body of an invoice), using the
--     prices CHARGED on the job, not today's catalogue prices.
-- ---------------------------------------------------------------------
SET @job_id = 1;

SELECT line_type, code, description, technician, quantity, unit_price, line_total
FROM (
    SELECT 'service'               AS line_type,
           sc.service_code         AS code,
           sc.name                 AS description,
           COALESCE(t.full_name, '(unassigned)') AS technician,
           1                       AS quantity,
           js.price_charged        AS unit_price,
           js.price_charged        AS line_total,
           1                       AS sort_group
      FROM job_services js
      JOIN service_catalog sc ON sc.service_id   = js.service_id
      LEFT JOIN technicians t ON t.technician_id = js.technician_id
     WHERE js.job_id = @job_id
    UNION ALL
    SELECT 'part',
           p.part_code,
           p.name,
           NULL,
           jp.quantity,
           jp.unit_price_charged,
           jp.line_total,
           2
      FROM job_parts jp
      JOIN parts p ON p.part_id = jp.part_id
     WHERE jp.job_id = @job_id
) AS job_lines
ORDER BY sort_group, code;


-- ---------------------------------------------------------------------
-- (c) INVOICE TOTALS, PAID AMOUNTS AND OUTSTANDING BALANCES
--     Uses the v_invoice_balances view (defined in 01_schema.sql).
--     The "paid" figure is always summed from the payments table, so it
--     can never disagree with the actual instalments.
-- ---------------------------------------------------------------------
SELECT invoice_no,
       customer_name,
       issued_at,
       total_amount,
       amount_paid,
       balance_due,
       payment_status,
       last_payment_at
  FROM v_invoice_balances
 ORDER BY issued_at;

-- (c-2) Same thing written out WITHOUT the view, for reference
SELECT i.invoice_no,
       i.total_amount,
       COALESCE(SUM(p.amount), 0)                  AS amount_paid,
       i.total_amount - COALESCE(SUM(p.amount), 0) AS balance_due
  FROM invoices i
  LEFT JOIN payments p ON p.invoice_id = i.invoice_id
 GROUP BY i.invoice_id, i.invoice_no, i.total_amount
 ORDER BY i.invoice_no;

-- (c-3) Total still owed per customer (manager view)
SELECT customer_name,
       COUNT(*)          AS invoices,
       SUM(total_amount) AS billed,
       SUM(amount_paid)  AS paid,
       SUM(balance_due)  AS outstanding
  FROM v_invoice_balances
 GROUP BY customer_id, customer_name
HAVING outstanding > 0
 ORDER BY outstanding DESC;


-- ---------------------------------------------------------------------
-- (d) COMPLETED JOBS PER BRANCH FOR A MONTH
--     LEFT JOIN so branches with zero jobs still appear.
--     A half-open date range (>= start AND < next month) is used instead of
--     MONTH(completed_at) = 11 so MySQL can use the
--     idx_jobs_branch_status_completed index.
-- ---------------------------------------------------------------------
SET @month_start = '2026-11-01';

SELECT br.branch_id,
       br.name                              AS branch,
       COUNT(j.job_id)                      AS completed_jobs,
       COALESCE(SUM(i.total_amount), 0)     AS invoiced_amount
  FROM branches br
  LEFT JOIN jobs j
         ON j.branch_id     = br.branch_id
        AND j.status        = 'completed'
        AND j.completed_at >= @month_start
        AND j.completed_at <  @month_start + INTERVAL 1 MONTH
  LEFT JOIN invoices i ON i.job_id = j.job_id
 GROUP BY br.branch_id, br.name
 ORDER BY completed_jobs DESC, br.name;


-- ---------------------------------------------------------------------
-- (e) JOBS ASSIGNED TO A TECHNICIAN
--     One row per service the technician was assigned on each job.
-- ---------------------------------------------------------------------
SET @technician_id = 3;   -- Faisal Iqbal, DHA Phase 5

SELECT t.full_name                    AS technician,
       br.name                        AS branch,
       j.job_id,
       v.registration_no,
       c.full_name                    AS customer,
       sc.name                        AS service,
       js.price_charged,
       j.status                       AS job_status,
       j.opened_at,
       j.completed_at
  FROM job_services js
  JOIN technicians     t  ON t.technician_id = js.technician_id
  JOIN jobs            j  ON j.job_id        = js.job_id
  JOIN branches        br ON br.branch_id    = j.branch_id
  JOIN vehicles        v  ON v.vehicle_id    = j.vehicle_id
  JOIN customers       c  ON c.customer_id   = j.customer_id
  JOIN service_catalog sc ON sc.service_id   = js.service_id
 WHERE js.technician_id = @technician_id
 ORDER BY j.opened_at DESC;


-- ---------------------------------------------------------------------
-- PROOF: the catalogue price change did not touch Ali's invoice
-- ---------------------------------------------------------------------
SELECT 'Oil change: catalogue now'     AS item, standard_price AS amount FROM service_catalog WHERE service_code = 'OIL_CHANGE'
UNION ALL
SELECT 'Oil change: charged on job 1', price_charged FROM job_services WHERE job_id = 1 AND service_id = 1
UNION ALL
SELECT 'Oil filter: catalogue now',    unit_price FROM parts WHERE part_code = 'OF-001'
UNION ALL
SELECT 'Oil filter: charged on job 1', unit_price_charged FROM job_parts WHERE job_id = 1 AND part_id = 1
UNION ALL
SELECT 'INV-2026-0001 total',          total_amount FROM invoices WHERE invoice_no = 'INV-2026-0001';
