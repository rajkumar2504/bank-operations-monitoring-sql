-- =====================================================================
-- BANK OPERATIONS MONITORING PROJECT — SCHEMA (MySQL / MariaDB)
-- =====================================================================

CREATE DATABASE bank_ops;
USE bank_ops;

SELECT * FROM information_schema.tables
WHERE table_schema='bank_ops';


SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS audit_log;
DROP TABLE IF EXISTS control_checks;
DROP TABLE IF EXISTS client_queries;
DROP TABLE IF EXISTS exceptions_log;
DROP TABLE IF EXISTS sla_targets;
DROP TABLE IF EXISTS payment_instructions;
DROP TABLE IF EXISTS transactions;
DROP TABLE IF EXISTS loans;
DROP TABLE IF EXISTS accounts;
DROP TABLE IF EXISTS employees;
DROP TABLE IF EXISTS branches;
DROP TABLE IF EXISTS customers;

SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- CORE BANKING TABLES
-- ---------------------------------------------------------------------

CREATE TABLE branches (
    branch_id       INT AUTO_INCREMENT PRIMARY KEY,
    branch_name     VARCHAR(100) NOT NULL,
    ifsc_code       VARCHAR(20) UNIQUE NOT NULL,
    city            VARCHAR(60),
    country         VARCHAR(60)
) ENGINE=InnoDB;

CREATE TABLE employees (
    employee_id     INT AUTO_INCREMENT PRIMARY KEY,
    branch_id       INT,
    full_name       VARCHAR(100) NOT NULL,
    role            VARCHAR(60) NOT NULL,       -- e.g. 'Ops Apprentice','Ops Manager','Analyst'
    team            VARCHAR(60),                -- e.g. 'Payments Ops','Client Services','Controls'
    hire_date       DATE NOT NULL,
    FOREIGN KEY (branch_id) REFERENCES branches(branch_id)
) ENGINE=InnoDB;

CREATE TABLE customers (
    customer_id     INT AUTO_INCREMENT PRIMARY KEY,
    full_name       VARCHAR(100) NOT NULL,
    dob             DATE,
    email           VARCHAR(100),
    phone           VARCHAR(30),
    kyc_status      VARCHAR(20) DEFAULT 'Verified', -- Verified/Pending/Rejected
    created_at      DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE accounts (
    account_id      INT AUTO_INCREMENT PRIMARY KEY,
    customer_id     INT,
    branch_id       INT,
    account_type    VARCHAR(20) NOT NULL,       -- Savings/Current
    balance         DECIMAL(14,2) NOT NULL DEFAULT 0 CHECK (balance >= 0),
    open_date       DATE NOT NULL,
    status          VARCHAR(20) DEFAULT 'Active', -- Active/Dormant/Closed
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    FOREIGN KEY (branch_id) REFERENCES branches(branch_id)
) ENGINE=InnoDB;

CREATE TABLE loans (
    loan_id         INT AUTO_INCREMENT PRIMARY KEY,
    customer_id     INT,
    principal       DECIMAL(14,2) NOT NULL,
    interest_rate   DECIMAL(5,2) NOT NULL,
    tenure_months   INT NOT NULL,
    status          VARCHAR(20) DEFAULT 'Active', -- Active/Closed/Default
    disbursed_date  DATE NOT NULL,
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- OPERATIONS / PAYMENTS TABLES (the apprenticeship-relevant layer)
-- ---------------------------------------------------------------------

CREATE TABLE payment_instructions (
    instruction_id        INT AUTO_INCREMENT PRIMARY KEY,
    account_id            INT,
    payment_type          VARCHAR(30) NOT NULL,   -- Domestic/International/RTGS/SWIFT/Standing Order
    amount                DECIMAL(14,2) NOT NULL,
    priority              VARCHAR(20) DEFAULT 'Normal', -- Normal/Urgent
    received_at           DATETIME NOT NULL,
    requested_value_date  DATE NOT NULL,
    FOREIGN KEY (account_id) REFERENCES accounts(account_id)
) ENGINE=InnoDB;

CREATE TABLE transactions (
    transaction_id            INT AUTO_INCREMENT PRIMARY KEY,
    instruction_id            INT,
    account_id                INT NOT NULL,
    transaction_type          VARCHAR(20) NOT NULL,   -- Deposit/Withdrawal/Transfer/Payment
    amount                    DECIMAL(14,2) NOT NULL,
    status                    VARCHAR(20) NOT NULL DEFAULT 'Pending', -- Pending/Processing/Completed/Failed/Reversed
    processed_by              INT,
    created_at                DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expected_settlement_date  DATE,
    actual_settlement_date    DATE,
    processing_time_seconds   INT,
    balance_after             DECIMAL(14,2),
    FOREIGN KEY (instruction_id) REFERENCES payment_instructions(instruction_id),
    FOREIGN KEY (account_id) REFERENCES accounts(account_id),
    FOREIGN KEY (processed_by) REFERENCES employees(employee_id)
) ENGINE=InnoDB;

CREATE TABLE sla_targets (
    sla_id                INT AUTO_INCREMENT PRIMARY KEY,
    transaction_type      VARCHAR(20) NOT NULL,
    max_processing_hours  INT NOT NULL
) ENGINE=InnoDB;

CREATE TABLE exceptions_log (
    exception_id      INT AUTO_INCREMENT PRIMARY KEY,
    transaction_id    INT,
    exception_type    VARCHAR(60) NOT NULL,  -- e.g. 'Failed Settlement','Data Mismatch','Duplicate Payment'
    raised_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    resolved_at       DATETIME,
    resolved_by       INT,
    status            VARCHAR(20) DEFAULT 'Open',   -- Open/In Progress/Resolved
    FOREIGN KEY (transaction_id) REFERENCES transactions(transaction_id),
    FOREIGN KEY (resolved_by) REFERENCES employees(employee_id)
) ENGINE=InnoDB;

CREATE TABLE client_queries (
    query_id             INT AUTO_INCREMENT PRIMARY KEY,
    customer_id          INT,
    query_type           VARCHAR(60) NOT NULL,  -- e.g. 'Payment Delay','Statement Request','Dispute'
    raised_at            DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    resolved_at          DATETIME,
    handled_by           INT,
    satisfaction_score   INT CHECK (satisfaction_score BETWEEN 1 AND 5),
    resolution_notes     TEXT,
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    FOREIGN KEY (handled_by) REFERENCES employees(employee_id)
) ENGINE=InnoDB;

CREATE TABLE control_checks (
    check_id             INT AUTO_INCREMENT PRIMARY KEY,
    check_type           VARCHAR(60) NOT NULL,  -- e.g. 'Daily Reconciliation','Large Transaction Review'
    performed_by         INT,
    check_date           DATE NOT NULL,
    discrepancy_found    TINYINT(1) DEFAULT 0,
    discrepancy_amount   DECIMAL(14,2) DEFAULT 0,
    notes                TEXT,
    FOREIGN KEY (performed_by) REFERENCES employees(employee_id)
) ENGINE=InnoDB;

CREATE TABLE audit_log (
    log_id          INT AUTO_INCREMENT PRIMARY KEY,
    table_name      VARCHAR(60) NOT NULL,
    record_id       INT NOT NULL,
    action          VARCHAR(20) NOT NULL,   -- INSERT/UPDATE/DELETE
    performed_by    INT,
    performed_at    DATETIME DEFAULT CURRENT_TIMESTAMP,
    details         TEXT,
    FOREIGN KEY (performed_by) REFERENCES employees(employee_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Helpful indexes for the reporting queries
-- ---------------------------------------------------------------------
CREATE INDEX idx_txn_status ON transactions(status);
CREATE INDEX idx_txn_created ON transactions(created_at);
CREATE INDEX idx_exceptions_status ON exceptions_log(status);
CREATE INDEX idx_queries_resolved ON client_queries(resolved_at);