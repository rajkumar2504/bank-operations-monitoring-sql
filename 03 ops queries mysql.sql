-- =====================================================================
-- OPERATIONS ANALYTICS QUERIES (MySQL / MariaDB)
-- Each section maps to a responsibility from the Operations Apprentice JD.
-- Tested against MySQL 8 / MariaDB 10.11.
-- =====================================================================


-- =====================================================================
-- 1. "Ensure transactions are completed accurately and on time"
-- =====================================================================

-- 1a. Transactions that breached their SLA (actual settlement later than expected)
SELECT
    t.transaction_id,
    t.transaction_type,
    t.status,
    t.created_at,
    t.expected_settlement_date,
    t.actual_settlement_date,
    ROUND(t.processing_time_seconds / 3600.0, 1) AS processing_hours
FROM transactions t
WHERE t.actual_settlement_date > t.expected_settlement_date
ORDER BY t.actual_settlement_date DESC;

-- 1b. Daily volume by status — quick pulse check on processing health
SELECT
    DATE(created_at) AS txn_date,
    status,
    COUNT(*) AS txn_count,
    ROUND(SUM(amount), 2) AS total_amount
FROM transactions
GROUP BY DATE(created_at), status
ORDER BY txn_date DESC, status;

-- 1c. Average processing time by transaction type vs SLA target
SELECT
    pi.payment_type,
    s.max_processing_hours AS sla_target_hours,
    ROUND(AVG(t.processing_time_seconds) / 3600.0, 1) AS avg_actual_hours,
    ROUND(AVG(t.processing_time_seconds) / 3600.0 - s.max_processing_hours, 1) AS hours_over_sla,
    COUNT(*) AS txn_count
FROM transactions t
JOIN payment_instructions pi ON pi.instruction_id = t.instruction_id
JOIN sla_targets s ON s.transaction_type = pi.payment_type
GROUP BY pi.payment_type, s.max_processing_hours
ORDER BY hours_over_sla DESC;


-- =====================================================================
-- 2. "Monitor operational performance and customer service standards"
-- =====================================================================

-- 2a. Client query resolution time (avg) by query type
-- MySQL: use TIMESTAMPDIFF instead of JULIANDAY
SELECT
    query_type,
    COUNT(*) AS total_queries,
    SUM(CASE WHEN resolved_at IS NULL THEN 1 ELSE 0 END) AS unresolved,
    ROUND(AVG(TIMESTAMPDIFF(MINUTE, raised_at, resolved_at)) / 60.0, 1) AS avg_resolution_hours,
    ROUND(AVG(satisfaction_score), 2) AS avg_satisfaction
FROM client_queries
GROUP BY query_type
ORDER BY unresolved DESC;

-- 2b. Queries still open longer than 48 hours (breach candidates)
SELECT
    query_id, customer_id, query_type, raised_at,
    ROUND(TIMESTAMPDIFF(MINUTE, raised_at, NOW()) / 60.0, 1) AS hours_open
FROM client_queries
WHERE resolved_at IS NULL
ORDER BY hours_open DESC;

-- 2c. Employee-level performance: queries handled + avg satisfaction
SELECT
    e.full_name,
    e.team,
    COUNT(cq.query_id) AS queries_handled,
    ROUND(AVG(cq.satisfaction_score), 2) AS avg_satisfaction
FROM employees e
JOIN client_queries cq ON cq.handled_by = e.employee_id
GROUP BY e.employee_id, e.full_name, e.team
HAVING COUNT(cq.query_id) >= 3
ORDER BY avg_satisfaction DESC;


-- =====================================================================
-- 3. "Track key metrics and maintain data to support reporting"
-- =====================================================================

-- 3a. Daily Ops Dashboard — one row per day, key metrics side by side
SELECT
    DATE(t.created_at) AS report_date,
    COUNT(*) AS txns_processed,
    SUM(CASE WHEN t.status = 'Failed' THEN 1 ELSE 0 END) AS failed_txns,
    ROUND(100.0 * SUM(CASE WHEN t.status = 'Failed' THEN 1 ELSE 0 END) / COUNT(*), 2) AS failure_rate_pct,
    ROUND(SUM(t.amount), 2) AS total_value_processed
FROM transactions t
GROUP BY DATE(t.created_at)
ORDER BY report_date DESC;

-- 3b. Running (cumulative) total of transaction volume — window function
SELECT
    report_date,
    txns_processed,
    SUM(txns_processed) OVER (ORDER BY report_date) AS running_total_txns
FROM (
    SELECT DATE(created_at) AS report_date, COUNT(*) AS txns_processed
    FROM transactions
    GROUP BY DATE(created_at)
) AS daily
ORDER BY report_date;

-- 3c. Rank branches by exception rate (which branch needs the most support)
SELECT
    b.branch_name,
    COUNT(DISTINCT t.transaction_id) AS total_txns,
    COUNT(DISTINCT el.exception_id) AS exceptions,
    ROUND(100.0 * COUNT(DISTINCT el.exception_id) / COUNT(DISTINCT t.transaction_id), 2) AS exception_rate_pct,
    RANK() OVER (ORDER BY 1.0 * COUNT(DISTINCT el.exception_id) / COUNT(DISTINCT t.transaction_id) DESC) AS risk_rank
FROM transactions t
JOIN accounts a ON a.account_id = t.account_id
JOIN branches b ON b.branch_id = a.branch_id
LEFT JOIN exceptions_log el ON el.transaction_id = t.transaction_id
GROUP BY b.branch_name
ORDER BY exception_rate_pct DESC;


-- =====================================================================
-- 4. "Support managers in overseeing transactions and meeting payment
--     obligations"
-- =====================================================================

-- 4a. Upcoming/overdue payment obligations not yet settled
SELECT
    pi.instruction_id,
    pi.payment_type,
    pi.amount,
    pi.priority,
    pi.requested_value_date,
    t.status,
    CASE WHEN pi.requested_value_date < CURDATE() AND t.status != 'Completed'
         THEN 'OVERDUE' ELSE 'On Track' END AS obligation_status
FROM payment_instructions pi
JOIN transactions t ON t.instruction_id = pi.instruction_id
WHERE t.status != 'Completed'
ORDER BY pi.requested_value_date ASC;

-- 4b. High-value payments still pending (risk of missing cutoff)
SELECT
    t.transaction_id, t.amount, t.status, t.created_at, t.expected_settlement_date
FROM transactions t
WHERE t.status IN ('Pending','Processing')
  AND t.amount > 20000
ORDER BY t.amount DESC;


-- =====================================================================
-- 5. "Operational risk, controls, and regulatory requirements"
-- =====================================================================

-- 5a. Control checks that found discrepancies (biggest risk items first)
SELECT
    cc.check_id, cc.check_type, cc.check_date, e.full_name AS performed_by,
    cc.discrepancy_amount, cc.notes
FROM control_checks cc
JOIN employees e ON e.employee_id = cc.performed_by
WHERE cc.discrepancy_found = 1
ORDER BY cc.discrepancy_amount DESC;

-- 5b. Large transactions above reporting threshold (AML-style flagging)
SELECT
    t.transaction_id, t.amount, t.transaction_type, t.status, t.created_at,
    a.account_id, c.full_name AS customer_name, c.kyc_status
FROM transactions t
JOIN accounts a ON a.account_id = t.account_id
JOIN customers c ON c.customer_id = a.customer_id
WHERE t.amount > 50000
ORDER BY t.amount DESC;

-- 5c. Open exceptions older than 24 hours — unresolved risk items
SELECT
    el.exception_id, el.exception_type, el.raised_at, el.status,
    ROUND(TIMESTAMPDIFF(MINUTE, el.raised_at, NOW()) / 60.0, 1) AS hours_open
FROM exceptions_log el
WHERE el.status != 'Resolved'
ORDER BY hours_open DESC;


-- =====================================================================
-- 6. "Contribute to continuous improvement initiatives"
-- =====================================================================

-- 6a. Root-cause breakdown of exceptions — where's the biggest lever?
SELECT
    exception_type,
    COUNT(*) AS occurrences,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM exceptions_log), 2) AS pct_of_all_exceptions,
    SUM(CASE WHEN status = 'Resolved' THEN 1 ELSE 0 END) AS resolved_count
FROM exceptions_log
GROUP BY exception_type
ORDER BY occurrences DESC;

-- 6b. Weekly trend of exception rate — is it improving over time?
-- MySQL: use YEARWEEK() instead of SQLite's STRFTIME('%Y-%W', ...)
SELECT
    YEARWEEK(t.created_at, 3) AS year_week,
    COUNT(DISTINCT t.transaction_id) AS total_txns,
    COUNT(DISTINCT el.exception_id) AS exceptions,
    ROUND(100.0 * COUNT(DISTINCT el.exception_id) / COUNT(DISTINCT t.transaction_id), 2) AS exception_rate_pct
FROM transactions t
LEFT JOIN exceptions_log el ON el.transaction_id = t.transaction_id
GROUP BY year_week
ORDER BY year_week;